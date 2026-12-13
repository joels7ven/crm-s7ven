// Edge function: waha-entrada (P1 · Espelho WAHA).
// Recebe os webhooks da WAHA de um canal cadastrado e grava contato, conversa e mensagem (idempotente, R-11).
// URL: <SUPABASE_URL>/functions/v1/waha-entrada?canal=<id do canal>
// Segurança (R-10, R-12, R-70):
//   - o canal vem da URL e precisa existir; a empresa sai do canal, nunca do conteúdo;
//   - a assinatura HMAC-SHA512 da WAHA (cabeçalho X-Webhook-Hmac) é conferida com o secret cujo NOME
//     está em canais.segredo_hmac_ref; a sessão do evento precisa ser a do canal;
//   - a chave da API da WAHA (para baixar mídia) vem do secret em canais.segredo_api_ref.
// Eventos tratados: message, message.any, message.revoked, session.status. Os demais são registrados como ignorados.
import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  extensaoDoMime,
  iguaisTempoConstante,
  idApagado,
  normalizarMensagem,
  urlMidiaNoCanal,
} from '../_shared/waha.ts';

const LIMITE_MIDIA = 25 * 1024 * 1024;

type Canal = {
  id: string;
  empresa_id: string;
  sessao: string;
  url_base: string;
  segredo_hmac_ref: string;
  segredo_api_ref: string;
  ativo: boolean;
};

declare const EdgeRuntime: { waitUntil(p: Promise<unknown>): void } | undefined;

const responder = (status: number, corpo: Record<string, unknown>) =>
  new Response(JSON.stringify(corpo), { status, headers: { 'Content-Type': 'application/json' } });

function chaveNova(nome: string): string | undefined {
  try {
    const mapa = JSON.parse(Deno.env.get(nome) ?? '{}') as Record<string, string>;
    return mapa['default'];
  } catch {
    return undefined;
  }
}

async function hmacSha512Hex(chave: string, corpo: string): Promise<string> {
  const k = await crypto.subtle.importKey('raw', new TextEncoder().encode(chave), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign']);
  const assinatura = await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(corpo));
  return Array.from(new Uint8Array(assinatura), (b) => b.toString(16).padStart(2, '0')).join('');
}

const url = Deno.env.get('SUPABASE_URL') ?? '';
const chaveServico = chaveNova('SUPABASE_SECRET_KEYS') ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const banco = createClient(url, chaveServico, { auth: { persistSession: false } });

async function registrarEvento(canal: string, evento: string, idEvento: string | null, resultado: string, detalhe?: string, status?: string) {
  const { error } = await banco.rpc('canal_registrar_evento', {
    p_canal: canal, p_evento: evento, p_id_evento: idEvento, p_resultado: resultado,
    p_detalhe: detalhe ?? null, p_status_sessao: status ?? null,
  });
  if (error) console.error('canal_registrar_evento', error.message);
}

async function baixarMidia(canal: Canal, mensagemId: string, conversaId: string, urlMidia: string | null, mime: string | null) {
  const marcar = async (status: string, path?: string, bytes?: number, erro?: string) => {
    const { error } = await banco.rpc('canal_marcar_midia', {
      p_mensagem: mensagemId, p_status: status, p_path: path ?? null, p_bytes: bytes ?? null, p_erro: erro ?? null,
    });
    if (error) console.error('canal_marcar_midia', error.message);
  };
  try {
    if (!urlMidia) return await marcar('falhou', undefined, undefined, 'A WAHA não baixou a mídia (sem URL).');
    const destino = urlMidiaNoCanal(urlMidia, canal.url_base);
    if (!destino) return await marcar('falhou', undefined, undefined, 'URL de mídia fora da API da WAHA.');
    const chaveApi = Deno.env.get(canal.segredo_api_ref);
    if (!chaveApi) return await marcar('falhou', undefined, undefined, `Secret ${canal.segredo_api_ref} não configurado.`);

    const resposta = await fetch(destino, { headers: { 'X-Api-Key': chaveApi } });
    if (!resposta.ok) return await marcar('falhou', undefined, undefined, `WAHA respondeu ${resposta.status} ao baixar a mídia.`);
    const tamanho = Number(resposta.headers.get('content-length') ?? '0');
    if (tamanho > LIMITE_MIDIA) {
      await resposta.body?.cancel();
      return await marcar('ignorada', undefined, tamanho, 'Arquivo maior que 25 MB.');
    }
    const bytes = new Uint8Array(await resposta.arrayBuffer());
    if (bytes.byteLength > LIMITE_MIDIA) return await marcar('ignorada', undefined, bytes.byteLength, 'Arquivo maior que 25 MB.');

    const tipo = mime || resposta.headers.get('content-type') || 'application/octet-stream';
    const caminho = `${canal.empresa_id}/${conversaId}/${mensagemId}.${extensaoDoMime(tipo)}`;
    const { error } = await banco.storage.from('midia').upload(caminho, bytes, { contentType: tipo.split(';')[0], upsert: true });
    if (error) return await marcar('falhou', undefined, undefined, `Storage: ${error.message}`);
    await marcar('ok', caminho, bytes.byteLength);
  } catch (erro) {
    await marcar('falhou', undefined, undefined, `Erro ao baixar a mídia: ${(erro as Error).message}`);
  }
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return responder(405, { ok: false, erro: 'Método não permitido.' });
  if (!url || !chaveServico) return responder(500, { ok: false, erro: 'Configuração do servidor incompleta.' });

  const canalId = new URL(req.url).searchParams.get('canal') ?? '';
  if (!/^[0-9a-f-]{36}$/i.test(canalId)) return responder(404, { ok: false, erro: 'Canal não informado.' });

  const { data: canal, error: erroCanal } = await banco
    .from('canais')
    .select('id, empresa_id, sessao, url_base, segredo_hmac_ref, segredo_api_ref, ativo')
    .eq('id', canalId)
    .maybeSingle<Canal>();
  if (erroCanal) return responder(500, { ok: false, erro: 'Falha ao ler o canal.' });
  if (!canal) return responder(404, { ok: false, erro: 'Canal não encontrado.' });

  const bruto = await req.text();

  // Assinatura HMAC (sha512, hexadecimal), calculada sobre o corpo exato recebido.
  const segredo = (Deno.env.get(canal.segredo_hmac_ref) ?? '').trim();
  if (!segredo) {
    await registrarEvento(canal.id, 'assinatura', null, 'erro', `Secret ${canal.segredo_hmac_ref} não configurado.`);
    return responder(500, { ok: false, erro: 'Canal sem segredo configurado.' });
  }
  const recebida = (req.headers.get('x-webhook-hmac') ?? '').trim().toLowerCase();
  if (!recebida) {
    // Diagnóstico sem expor valores: só os NOMES dos cabeçalhos x-webhook-* recebidos.
    const nomes = [...req.headers.keys()].filter((h) => h.startsWith('x-webhook')).join(', ') || 'nenhum';
    // Só o TIPO do evento e se a sessão é a do canal (sem gravar conteúdo), para achar a origem.
    let tipo = '?';
    let mesmaSessao = '?';
    try {
      const c = JSON.parse(bruto) as Record<string, unknown>;
      tipo = String(c.event ?? '?').slice(0, 40);
      mesmaSessao = String(c.session ?? '') === canal.sessao ? 'sim' : 'não';
    } catch { /* corpo não é JSON */ }
    // A WAHA não assina o session.status. Não confiamos no conteúdo (não muda o status do canal),
    // mas também não é erro: fica registrado como ignorado e responde 200 para a WAHA não repetir.
    if (tipo === 'session.status' && mesmaSessao === 'sim') {
      await registrarEvento(canal.id, 'session.status', null, 'ignorado', 'Sem assinatura: a WAHA não assina este evento. Não altera o status do canal.');
      return responder(200, { ok: true, ignorado: true });
    }
    await registrarEvento(canal.id, 'assinatura', null, 'erro',
      `Cabeçalho X-Webhook-Hmac ausente (evento ${tipo}, sessão do canal: ${mesmaSessao}, ${bruto.length} bytes). Cabeçalhos x-webhook recebidos: ${nomes}.`);
    return responder(401, { ok: false, erro: 'Assinatura ausente.' });
  }
  const esperada = await hmacSha512Hex(segredo, bruto);
  if (!iguaisTempoConstante(recebida, esperada)) {
    const algoritmo = req.headers.get('x-webhook-hmac-algorithm') ?? 'não informado';
    await registrarEvento(canal.id, 'assinatura', null, 'erro',
      `Assinatura HMAC não confere (algoritmo ${algoritmo}, ${recebida.length} caracteres): o valor do HMAC na WAHA é diferente do secret ${canal.segredo_hmac_ref}.`);
    return responder(401, { ok: false, erro: 'Assinatura inválida.' });
  }

  let corpo: Record<string, unknown>;
  try {
    corpo = JSON.parse(bruto) as Record<string, unknown>;
  } catch {
    await registrarEvento(canal.id, 'json', null, 'erro', 'Corpo não é JSON.');
    return responder(400, { ok: false, erro: 'Corpo inválido.' });
  }
  const evento = String(corpo.event ?? '');
  const idEvento = typeof corpo.id === 'string' ? corpo.id : null;

  if (String(corpo.session ?? '') !== canal.sessao) {
    await registrarEvento(canal.id, evento, idEvento, 'erro', 'Sessão do evento diferente da sessão do canal.');
    return responder(403, { ok: false, erro: 'Sessão não pertence ao canal.' });
  }
  if (!canal.ativo) {
    // Canal desligado: responde 200 para a WAHA não insistir, sem gravar nada.
    return responder(200, { ok: true, ignorado: 'canal desativado' });
  }

  if (evento === 'session.status') {
    const status = String((corpo.payload as Record<string, unknown> | undefined)?.status ?? '');
    await registrarEvento(canal.id, evento, idEvento, 'gravado', undefined, status || undefined);
    return responder(200, { ok: true });
  }

  if (evento === 'message.revoked') {
    const id = idApagado(corpo);
    if (!id) {
      await registrarEvento(canal.id, evento, idEvento, 'ignorado', 'Sem id da mensagem apagada.');
      return responder(200, { ok: true, ignorado: true });
    }
    const { error } = await banco.rpc('canal_marcar_apagada', { p_canal: canal.id, p_id_externo: id });
    await registrarEvento(canal.id, evento, idEvento, error ? 'erro' : 'gravado', error?.message);
    return error ? responder(500, { ok: false }) : responder(200, { ok: true });
  }

  if (evento !== 'message' && evento !== 'message.any') {
    await registrarEvento(canal.id, evento, idEvento, 'ignorado', 'Evento não usado pelo espelho.');
    return responder(200, { ok: true, ignorado: true });
  }

  const normal = normalizarMensagem(corpo);
  if (!normal.ok) {
    await registrarEvento(canal.id, evento, idEvento, 'ignorado', normal.motivo);
    return responder(200, { ok: true, ignorado: normal.motivo });
  }
  const m = normal.mensagem;
  const { data, error } = await banco.rpc('canal_registrar_mensagem', {
    p_canal: canal.id,
    p_msg: {
      id_externo: m.id_externo, direcao: m.direcao, origem: m.origem, tipo: m.tipo, texto: m.texto,
      enviada_em: m.enviada_em, jids: m.jids, telefone: m.telefone, nome_whatsapp: m.nome_whatsapp,
      tem_midia: m.tem_midia, midia_mime: m.midia_mime, midia_nome: m.midia_nome,
    },
  });
  if (error) {
    await registrarEvento(canal.id, evento, idEvento, 'erro', `Banco: ${error.message}`);
    // 500 faz a WAHA tentar de novo; a chave única impede duplicar.
    return responder(500, { ok: false, erro: 'Falha ao gravar.' });
  }
  const r = data as { repetida: boolean; mensagem_id: string; conversa_id: string; midia_status: string };
  await registrarEvento(canal.id, evento, idEvento, r.repetida ? 'repetido' : 'gravado');

  // Mídia: baixa depois de responder, para a WAHA não esperar. Numa repetição, só tenta de novo se falhou.
  const baixar = r.repetida ? r.midia_status === 'falhou' : r.midia_status === 'pendente';
  if (m.tem_midia && baixar) {
    const tarefa = baixarMidia(canal, r.mensagem_id, r.conversa_id, m.midia_url, m.midia_mime);
    if (typeof EdgeRuntime !== 'undefined') EdgeRuntime.waitUntil(tarefa);
    else await tarefa;
  }
  return responder(200, { ok: true, repetida: r.repetida });
});
