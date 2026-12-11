// Edge function: enviar-mensagem (P3 · Resposta pela caixa).
// O app grava o envio pelo banco (enviar_mensagem: responsável + versão, R-24) e chama esta função com o id.
// 1) Confere a sessão do usuário.
// 2) Reivindica o envio (pendente → enviando, uma vez só) com a chave secreta; o banco confere de novo
//    responsável e versão e bloqueia quem perdeu o atendimento.
// 3) Manda à WAHA do canal (POST /api/sendText) com a chave do secret em canais.segredo_api_ref (R-12).
// 4) Devolve o resultado ao banco (enviado com o id da WAHA, ou falhou com o motivo para reenviar).
// Canal `simulado` (ensaio): não chama a WAHA; confirma na hora ou, com #falha, falha só na 1ª tentativa.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { idDoEnvio } from '../_shared/waha.ts';

const cabecalhos = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
};
const responder = (status: number, corpo: Record<string, unknown>) =>
  new Response(JSON.stringify(corpo), { status, headers: cabecalhos });

function chaveNova(nome: string): string | undefined {
  try {
    const mapa = JSON.parse(Deno.env.get(nome) ?? '{}') as Record<string, string>;
    return mapa['default'];
  } catch {
    return undefined;
  }
}

const MOTIVOS: Record<string, string> = {
  bloqueado: 'O atendimento mudou de responsável. O envio foi bloqueado.',
  outro_autor: 'Este envio é de outra pessoa.',
  nao_encontrado: 'Envio não encontrado.',
  canal_desativado: 'O canal está desativado.',
  sem_destino: 'O contato não tem endereço de WhatsApp.',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cabecalhos });
  if (req.method !== 'POST') return responder(405, { ok: false, erro: 'Método não permitido.' });

  const autorizacao = req.headers.get('Authorization');
  if (!autorizacao) return responder(401, { ok: false, erro: 'Faça login novamente.' });
  let envioId = '';
  try {
    envioId = String(((await req.json()) as { envio_id?: string }).envio_id ?? '');
  } catch {
    return responder(400, { ok: false, erro: 'Pedido inválido.' });
  }
  if (!/^[0-9a-f-]{36}$/i.test(envioId)) return responder(400, { ok: false, erro: 'Envio inválido.' });

  const url = Deno.env.get('SUPABASE_URL') ?? '';
  const chaveAnon = chaveNova('SUPABASE_PUBLISHABLE_KEYS') ?? Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const chaveServico = chaveNova('SUPABASE_SECRET_KEYS') ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  if (!url || !chaveAnon || !chaveServico) return responder(500, { ok: false, erro: 'Configuração do servidor incompleta.' });

  const token = autorizacao.replace(/^Bearer\s+/i, '');
  const comoUsuario = createClient(url, chaveAnon, { auth: { persistSession: false } });
  const { data: sessao, error: erroSessao } = await comoUsuario.auth.getUser(token);
  if (erroSessao || !sessao.user) return responder(401, { ok: false, erro: 'Sessão expirada. Faça login novamente.' });

  const banco = createClient(url, chaveServico, { auth: { persistSession: false } });
  const { data: alvo, error: erroAlvo } = await banco.rpc('canal_reivindicar_envio', { p_envio: envioId, p_usuario: sessao.user.id });
  if (erroAlvo) {
    console.error('canal_reivindicar_envio', erroAlvo.message);
    return responder(500, { ok: false, erro: 'Não foi possível preparar o envio.' });
  }
  const a = alvo as { ok: boolean; motivo?: string; tentativa?: number; tipo?: string; texto?: string; chat_id?: string; sessao?: string; url_base?: string; segredo_api_ref?: string };
  if (!a.ok) {
    const motivo = a.motivo ?? '';
    if (motivo.startsWith('status_')) return responder(200, { ok: true, status: motivo.slice(7), repetido: true });
    return responder(409, { ok: false, erro: MOTIVOS[motivo] ?? 'Envio recusado.', motivo });
  }

  const concluir = async (ok: boolean, idExterno: string | null, erro: string | null) => {
    const { error } = await banco.rpc('canal_concluir_envio', { p_envio: envioId, p_ok: ok, p_id_externo: idExterno, p_erro: erro });
    if (error) console.error('canal_concluir_envio', error.message);
  };

  // Canal de ensaio: nada sai para o WhatsApp. "#falha" no texto simula uma falha só na primeira tentativa,
  // para treinar o Reenviar (a segunda passa).
  if (a.tipo === 'simulado') {
    if ((a.texto ?? '').includes('#falha') && (a.tentativa ?? 1) <= 1) {
      await concluir(false, null, 'Falha simulada (ensaio). Clique em Reenviar ou Editar.');
      return responder(502, { ok: false, erro: 'Falha simulada (ensaio).' });
    }
    await concluir(true, `true_${a.chat_id}_SIM${crypto.randomUUID().replaceAll('-', '')}`, null);
    return responder(200, { ok: true, status: 'enviado', simulado: true });
  }

  const chaveApi = Deno.env.get(a.segredo_api_ref ?? '');
  if (!chaveApi) {
    await concluir(false, null, `Secret ${a.segredo_api_ref} não configurado.`);
    return responder(502, { ok: false, erro: 'Canal sem chave da WAHA configurada.' });
  }

  try {
    const resposta = await fetch(`${a.url_base}/api/sendText`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Api-Key': chaveApi },
      body: JSON.stringify({ session: a.sessao, chatId: a.chat_id, text: a.texto, linkPreview: true }),
      signal: AbortSignal.timeout(20000),
    });
    const corpo = await resposta.json().catch(() => null);
    if (!resposta.ok) {
      const detalhe = corpo && typeof corpo === 'object' ? JSON.stringify(corpo).slice(0, 200) : '';
      await concluir(false, null, `WAHA respondeu ${resposta.status}${detalhe ? `: ${detalhe}` : ''}`);
      return responder(502, { ok: false, erro: `O WhatsApp não aceitou a mensagem (${resposta.status}). Tente reenviar.` });
    }
    await concluir(true, idDoEnvio(corpo), null);
    return responder(200, { ok: true, status: 'enviado' });
  } catch (e) {
    const motivo = e instanceof Error && e.name === 'TimeoutError' ? 'A WAHA não respondeu em 20 s.' : 'Falha de conexão com a WAHA.';
    await concluir(false, null, motivo);
    return responder(502, { ok: false, erro: `${motivo} Tente reenviar.` });
  }
});
