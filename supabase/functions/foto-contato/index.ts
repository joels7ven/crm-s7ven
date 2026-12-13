import { createClient } from 'npm:@supabase/supabase-js@2';

const headers = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Cache-Control': 'no-store' };
const resposta = (status: number, foto: string | null = null) => Response.json({ foto }, { status, headers });
function chave(nome: string, antiga: string) {
  try { return (JSON.parse(Deno.env.get(nome) ?? '{}') as Record<string,string>).default ?? Deno.env.get(antiga) ?? ''; }
  catch { return ''; }
}
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers });
  if (req.method !== 'POST') return resposta(405);
  const authorization = req.headers.get('Authorization');
  if (!authorization) return resposta(401);
  const url = Deno.env.get('SUPABASE_URL') ?? '';
  const anon = chave('SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY');
  const secret = chave('SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !secret) return resposta(503);
  try {
    const usuario = createClient(url,anon,{ global: { headers: { Authorization: authorization } }, auth: { persistSession: false } });
    const { data: login, error: erroLogin } = await usuario.auth.getUser(authorization.replace(/^Bearer\s+/i,''));
    if (erroLogin || !login.user) return resposta(401);
    const corpo = await req.json() as { conversa_id?: string };
    if (!corpo.conversa_id || !/^[0-9a-f-]{36}$/i.test(corpo.conversa_id)) return resposta(400);
    // A leitura sob RLS decide o acesso; nenhum canal/telefone vem do navegador.
    const { data: conversa, error } = await usuario.from('conversas').select('canal_id,contato_id').eq('id',corpo.conversa_id).maybeSingle();
    if (error || !conversa) return resposta(403);
    const banco = createClient(url,secret,{ auth: { persistSession: false } });
    const { data: canal } = await banco.from('canais').select('tipo,ativo,rede,sessao,url_base,segredo_api_ref').eq('id',conversa.canal_id).maybeSingle();
    if (!canal || !canal.ativo || canal.tipo !== 'waha' || canal.rede !== 'whatsapp') return resposta(200);
    const { data: identidade } = await banco.from('contato_identidades').select('jid').eq('canal_id',conversa.canal_id)
      .eq('contato_id',conversa.contato_id).order('jid').limit(1).maybeSingle();
    const apiKey = Deno.env.get(canal.segredo_api_ref as string);
    if (!identidade || !apiKey) return resposta(200);
    const destino = new URL(`${String(canal.url_base).replace(/\/$/,'')}/api/contacts/profile-picture`);
    if (destino.protocol !== 'https:') return resposta(200);
    destino.searchParams.set('session',canal.sessao as string);
    destino.searchParams.set('contactId',identidade.jid as string);
    // Sem refresh: respeita o cache de 24 h da WAHA e a privacidade do contato.
    const resultado = await fetch(destino, { headers: { 'X-Api-Key': apiKey }, redirect: 'error', signal: AbortSignal.timeout(5000) });
    if (!resultado.ok) { await resultado.body?.cancel(); return resposta(200); }
    const foto = (await resultado.json() as { profilePictureURL?: string }).profilePictureURL;
    if (!foto) return resposta(200);
    const endereco = new URL(foto);
    if (endereco.protocol !== 'https:' || endereco.username || endereco.password) return resposta(200);
    return resposta(200,endereco.href);
  } catch { return resposta(200); }
});
