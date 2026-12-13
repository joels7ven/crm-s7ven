import { createClient } from 'npm:@supabase/supabase-js@2';
// @deno-types="npm:@types/web-push@3.6.4"
import webpush from 'npm:web-push@3.6.7';

type Entrega = { id: string; token: string; endpoint: string; p256dh: string; auth: string;
  empresa_id: string; usuario_id: string; conversa_id: string | null; tipo: string };
const titulos: Record<string, string> = {
  mensagem: 'Nova mensagem de cliente', atribuicao: 'Uma conversa chegou para você',
  fila: 'Cliente na fila', mencao: 'Você foi mencionado',
  atraso_primeira_resposta: 'Atraso na primeira resposta', fila_sem_vendedor: 'Cliente na fila sem vendedor',
};
function chaveServico() {
  try { return (JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}') as Record<string,string>).default
    ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''; } catch { return ''; }
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response(null, { status: 405 });
  const privateKey = Deno.env.get('VAPID_PRIVATE_KEY');
  const publicKey = Deno.env.get('VAPID_PUBLIC_KEY');
  const subject = Deno.env.get('VAPID_SUBJECT');
  const chave = chaveServico();
  if (!privateKey || !publicKey || !subject || !chave) return new Response('Configuração incompleta.', { status: 503 });
  const banco = createClient(Deno.env.get('SUPABASE_URL')!, chave, { auth: { persistSession: false } });
  // O token do disparo mora só no Vault (gerado pelo banco); o pg_net o envia e o banco confere.
  const recebido = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: confere } = await banco.rpc('push_token_confere', { p_token: recebido });
  if (confere !== true) return new Response(null, { status: 401 });
  const { data, error } = await banco.rpc('push_reivindicar');
  if (error) return new Response('Fila indisponível.', { status: 503 });
  let concluidos = 0;
  // Lote limitado e chamadas em paralelo: conclui antes do lease de dois minutos.
  await Promise.all((data as Entrega[]).map(async (item) => {
    let status = 0;
    try {
      const url = new URL(item.endpoint);
      if (url.protocol !== 'https:' || url.port || url.username || url.password ||
        !/^(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+\.notify\.windows\.com|web\.push\.apple\.com)$/.test(url.hostname)) {
        status = 410;
      } else {
        const caminho = `/empresa/${item.empresa_id}/caixa${item.conversa_id ? `?conversa=${item.conversa_id}` : ''}`;
        const pedido = webpush.generateRequestDetails({ endpoint: item.endpoint, keys: { p256dh: item.p256dh, auth: item.auth } },
          JSON.stringify({ id: item.id, usuario: item.usuario_id, titulo: titulos[item.tipo] ?? 'Novo aviso', texto: 'Abra o Chat Closer para ver.', url: caminho }),
          { vapidDetails: { subject, publicKey, privateKey }, TTL: 3600, urgency: 'high' });
        const resposta = await fetch(item.endpoint, { method: 'POST', headers: pedido.headers as Record<string,string>,
          body: pedido.body ? new Uint8Array(pedido.body) : undefined, redirect: 'error', signal: AbortSignal.timeout(10000) });
        status = resposta.status;
        await resposta.body?.cancel();
      }
    } catch { /* Não registrar endpoint, chaves nem dados privados. O lease permite retomar. */ }
    const { error: falha } = await banco.rpc('push_concluir', { p_id: item.id, p_token: item.token, p_status: status });
    if (!falha) concluidos++;
  }));
  return Response.json({ processados: concluidos });
});
