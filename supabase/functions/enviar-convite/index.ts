// Edge function: enviar-convite (P0).
// 1) Registra o convite chamando convidar_membro COM O TOKEN DE QUEM PEDIU (o banco confere a permissão, R-04).
// 2) Envia o e-mail de convite pelo Supabase Auth (SMTP da Brevo) usando a chave de serviço, que fica só aqui (R-70).
// Secret necessário: SITE_URL (endereço público do app). SUPABASE_URL e as chaves já vêm do próprio Supabase.
// Usa as chaves novas (SUPABASE_PUBLISHABLE_KEYS / SUPABASE_SECRET_KEYS); as legadas são só reserva,
// porque deixam de funcionar no fim de 2026. Com chaves novas, verify_jwt fica desligado e a função
// confere o usuário por conta própria (getUser + a permissão dentro de convidar_membro).
import { createClient } from 'npm:@supabase/supabase-js@2';

const cabecalhos = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
};

const responder = (status: number, corpo: Record<string, unknown>) =>
  new Response(JSON.stringify(corpo), { status, headers: cabecalhos });

const ROTULO_PAPEL: Record<string, string> = {
  admin: 'Administrador',
  gestor: 'Gestor',
  vendedor: 'Vendedor',
  financeiro: 'Financeiro',
};

function chaveNova(nome: string): string | undefined {
  try {
    const mapa = JSON.parse(Deno.env.get(nome) ?? '{}') as Record<string, string>;
    return mapa['default'];
  } catch {
    return undefined;
  }
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cabecalhos });
  if (req.method !== 'POST') return responder(405, { ok: false, erro: 'Método não permitido.' });

  const autorizacao = req.headers.get('Authorization');
  if (!autorizacao) return responder(401, { ok: false, erro: 'Faça login novamente.' });

  let corpo: { empresa_id?: string; email?: string; papel?: string };
  try {
    corpo = await req.json();
  } catch {
    return responder(400, { ok: false, erro: 'Pedido inválido.' });
  }
  const email = String(corpo.email ?? '').trim().toLowerCase();
  if (!corpo.empresa_id || !email || !corpo.papel) {
    return responder(400, { ok: false, erro: 'Informe empresa, e-mail e papel.' });
  }

  const url = Deno.env.get('SUPABASE_URL') ?? '';
  const chaveAnon = chaveNova('SUPABASE_PUBLISHABLE_KEYS') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const chaveServico = chaveNova('SUPABASE_SECRET_KEYS') ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const site = (Deno.env.get('SITE_URL') ?? '').replace(/\/+$/, '');
  if (!url || !chaveAnon || !chaveServico || !site) {
    return responder(500, { ok: false, erro: 'Configuração do servidor incompleta (SITE_URL).' });
  }

  // 1) Confere a sessão e registra o convite no banco com a identidade de quem pediu.
  const token = autorizacao.replace(/^Bearer\s+/i, '');
  const comoUsuario = createClient(url, chaveAnon, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false },
  });
  const { data: sessao, error: erroSessao } = await comoUsuario.auth.getUser(token);
  if (erroSessao || !sessao.user) return responder(401, { ok: false, erro: 'Sessão expirada. Faça login novamente.' });
  const { data: conviteId, error: erroConvite } = await comoUsuario.rpc('convidar_membro', {
    p_empresa: corpo.empresa_id,
    p_email: email,
    p_papel: corpo.papel,
  });
  if (erroConvite) {
    const status = erroConvite.code === '42501' ? 403 : 400;
    return responder(status, { ok: false, erro: erroConvite.message });
  }

  // 2) E-mail de convite. Quem já tem conta recebe o acesso no próximo login (aceitar_convites).
  //    Empresa e papel vão para o modelo do e-mail ({{ .Data.empresa }}, {{ .Data.papel_rotulo }}).
  const { data: empresa } = await comoUsuario.from('empresas').select('nome').eq('id', corpo.empresa_id).maybeSingle();
  const dadosEmail = {
    empresa: empresa?.nome ?? '',
    papel: corpo.papel,
    papel_rotulo: ROTULO_PAPEL[corpo.papel] ?? '',
  };
  const admin = createClient(url, chaveServico, { auth: { persistSession: false } });
  const { error: erroEmail } = await admin.auth.admin.inviteUserByEmail(email, {
    redirectTo: `${site}/definir-senha`,
    data: dadosEmail,
  });
  if (erroEmail) {
    const jaExiste = erroEmail.status === 422 || /already been registered|email_exists/i.test(erroEmail.message);
    if (jaExiste) {
      // Conta criada por um convite anterior, mas sem nenhum acesso ainda: manda o link de criar senha.
      const { data: situacao } = await admin.rpc('situacao_usuario_por_email', { p_email: email });
      if (situacao === 'pendente') {
        const { error: erroReenvio } = await admin.auth.resetPasswordForEmail(email, { redirectTo: `${site}/definir-senha` });
        if (!erroReenvio) return responder(200, { ok: true, convite_id: conviteId, email_enviado: true, reenvio: true });
        return responder(502, { ok: false, convite_id: conviteId, erro: 'O convite foi registrado, mas o e-mail não saiu. Tente reenviar em alguns minutos.' });
      }
      return responder(200, { ok: true, convite_id: conviteId, ja_tem_conta: true });
    }
    return responder(502, {
      ok: false,
      convite_id: conviteId,
      erro: 'O convite foi registrado, mas o e-mail não saiu. Tente reenviar em alguns minutos.',
    });
  }
  return responder(200, { ok: true, convite_id: conviteId, email_enviado: true });
});
