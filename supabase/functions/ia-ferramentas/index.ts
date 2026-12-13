// Edge function: ia-ferramentas (P4 · Virada da IA). Única porta da IA para o banco (R-52).
// Chamada pelo n8n (agente da empresa) com o cabeçalho `x-chave-ia` = secret IA_FERRAMENTAS_TOKEN.
// O n8n manda o canal (id do canal no Chat Closer) e o endereço do cliente (chatId/LID e/ou telefone).
//
// Ações (campo `acao`):
//   situacao       → modo (link|caixa), se a IA pode responder (pausa com humano/celular), loja aberta
//   encaminhar     → abre o atendimento com o cartão-resumo e diz ao agente o que responder
//   feedback       → elogio/reclamação/crítica/sugestão para a gestão
//   historico      → últimos atendimentos do cliente
// Toda resposta traz `instrucao_para_ia`: texto curto que o agente segue (o n8n não decide regra, R-60).
import { createClient } from 'npm:@supabase/supabase-js@2';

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

function iguais(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let dif = 0;
  for (let i = 0; i < a.length; i += 1) dif |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return dif === 0;
}

const url = Deno.env.get('SUPABASE_URL') ?? '';
const chaveServico = chaveNova('SUPABASE_SECRET_KEYS') ?? Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const banco = createClient(url, chaveServico, { auth: { persistSession: false } });

const txt = (v: unknown, max = 500) => (typeof v === 'string' ? v.trim().slice(0, max) : v == null ? '' : String(v).slice(0, max));

/** "2026-12-14T11:00:00Z" → "segunda-feira (14/12) às 07:00" no fuso de Cuiabá. */
function quando(iso: string | null | undefined): string {
  if (!iso) return '';
  const d = new Date(iso);
  const dia = new Intl.DateTimeFormat('pt-BR', { timeZone: 'America/Cuiaba', weekday: 'long', day: '2-digit', month: '2-digit' }).format(d);
  const hora = new Intl.DateTimeFormat('pt-BR', { timeZone: 'America/Cuiaba', hour: '2-digit', minute: '2-digit' }).format(d);
  return `${dia.replace(',', '')} às ${hora}`;
}

function instrucaoEncaminhar(r: Record<string, unknown>): string {
  if (r.modo !== 'caixa') {
    return 'MODO_LINK: a empresa ainda usa o modelo antigo. Siga o fluxo normal do seu prompt (ferramenta consultores_vendas e link).';
  }
  if (r.ok === false) {
    return 'ERRO_ENCAMINHAR: não consegui encaminhar agora. Diga ao cliente que você já avisou a equipe e que logo alguém responde por aqui. Não envie link.';
  }
  const base = 'ENCAMINHADO_CAIXA: o cliente continua NESTA conversa. NÃO envie link de consultor e NÃO chame agendar_confirmacao. Depois desta mensagem, pare de responder: a equipe assume.';
  if (r.situacao === 'com_vendedor') {
    return `${base} Diga, com suas palavras e curto: que ${r.vendedor} vai atender por aqui mesmo, em instantes.`;
  }
  if (r.situacao === 'na_fila') {
    return `${base} Diga, com suas palavras e curto: que o pedido já foi passado para a equipe e que o primeiro consultor livre responde por aqui mesmo.`;
  }
  return `${base} A loja está fechada. Diga que o pedido ficou registrado e que um consultor responde por aqui ${quando(r.proxima_abertura as string)}.`;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return responder(405, { ok: false, erro: 'metodo' });
  const segredo = (Deno.env.get('IA_FERRAMENTAS_TOKEN') ?? '').trim();
  if (!url || !chaveServico || !segredo) return responder(500, { ok: false, erro: 'configuracao' });
  if (!iguais((req.headers.get('x-chave-ia') ?? '').trim(), segredo)) return responder(401, { ok: false, erro: 'nao_autorizado' });

  let corpo: Record<string, unknown>;
  try {
    corpo = (await req.json()) as Record<string, unknown>;
  } catch {
    return responder(400, { ok: false, erro: 'json' });
  }
  const acao = txt(corpo.acao, 30);
  const canal = txt(corpo.canal, 40);
  if (!/^[0-9a-f-]{36}$/i.test(canal)) return responder(400, { ok: false, erro: 'canal' });
  const jid = txt(corpo.chat_id, 120) || null;
  const telefone = txt(corpo.telefone, 30) || null;
  if (!jid && !telefone) return responder(400, { ok: false, erro: 'cliente' });
  const base = { p_canal: canal, p_jid: jid, p_telefone: telefone };

  if (acao === 'situacao') {
    const { data, error } = await banco.rpc('ia_situacao', base);
    if (error) return responder(500, { ok: false, erro: 'banco' });
    const r = data as Record<string, unknown>;
    const instrucao = r.ia_pode_responder === false
      ? 'PAUSADA: um atendente humano está nesta conversa. Não responda.'
      : 'LIVRE: pode responder normalmente.';
    return responder(200, { ...r, instrucao_para_ia: instrucao });
  }

  if (acao === 'encaminhar') {
    const r0 = (corpo.resumo && typeof corpo.resumo === 'object' && !Array.isArray(corpo.resumo)) ? corpo.resumo as Record<string, unknown> : {};
    const resumo: Record<string, string> = {};
    for (const k of ['assunto', 'produto', 'quantidade', 'cidade', 'urgencia', 'observacao']) {
      const v = txt(r0[k], 300);
      if (v) resumo[k] = v;
    }
    const prioridade = Math.max(0, Math.min(100, Number(corpo.prioridade) || 0));
    const { data, error } = await banco.rpc('ia_encaminhar', { ...base, p_resumo: resumo, p_prioridade: prioridade });
    if (error) {
      console.error('ia_encaminhar', error.message);
      return responder(200, { ok: false, modo: 'caixa', instrucao_para_ia: instrucaoEncaminhar({ ok: false, modo: 'caixa' }) });
    }
    const r = data as Record<string, unknown>;
    return responder(200, { ...r, instrucao_para_ia: instrucaoEncaminhar(r) });
  }

  if (acao === 'feedback') {
    const { data, error } = await banco.rpc('ia_registrar_feedback', {
      ...base, p_tipo: txt(corpo.tipo, 20).toLowerCase(), p_texto: txt(corpo.texto, 2000), p_contexto: txt(corpo.contexto, 500),
    });
    if (error) return responder(500, { ok: false, erro: 'banco' });
    return responder(200, { ...(data as Record<string, unknown>), instrucao_para_ia: 'FEEDBACK_REGISTRADO: agradeça ao cliente e diga que a gestão vai ler.' });
  }

  if (acao === 'historico') {
    const { data, error } = await banco.rpc('ia_historico_contato', base);
    if (error) return responder(500, { ok: false, erro: 'banco' });
    return responder(200, data as Record<string, unknown>);
  }

  return responder(400, { ok: false, erro: 'acao' });
});
