// Regras do painel da gestão (design de 25/12/2026): o que vira "atenção" e em que nível.

/** Cliente na fila há mais que isso entra nos alertas. */
export const LIMITE_FILA_MIN = 5;
/** Cliente em atendimento sem resposta do vendedor há mais que isso entra nos alertas. */
export const LIMITE_RESPOSTA_MIN = 10;

export type NivelAtencao = 'perigo' | 'aviso' | 'info';

export type ItemAtencao = {
  chave: string;
  nivel: NivelAtencao;
  titulo: string;
  texto: string;
  minutos: number;
  conversaId?: string;
  alertaId?: number;
  acao: string;
};

export type AtendimentoPainel = {
  status: string;
  responsavel_id: string | null;
  chegou_em: string;
  prazo_resposta_em: string | null;
  resposta_atribuicao_em: string | null;
};

export type ConversaPainel = { id: string; ultima_mensagem_em: string | null; ultima_origem: string | null };

export type Feedback = {
  id: number;
  criado_em: string;
  lido_em: string | null;
  detalhes: { tipo?: string; texto?: string; conversa_id?: string | null };
};

export function minutosDesde(iso: string | null | undefined, agora = Date.now()) {
  return iso ? Math.max(0, Math.floor((agora - new Date(iso).getTime()) / 60000)) : 0;
}

export const tempo = (min: number) => (min < 1 ? 'menos de 1 min' : min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${min % 60} min`);

export function estaAtrasada(a: AtendimentoPainel, agora: number) {
  return a.status === 'em_atendimento' && !a.resposta_atribuicao_em && !!a.prazo_resposta_em && new Date(a.prazo_resposta_em).getTime() < agora;
}

const ORDEM: Record<NivelAtencao, number> = { perigo: 0, aviso: 1, info: 2 };

/** Junta tudo o que pede a gestão agora: reclamações, prazos estourados, esperas acima do normal e loja sem ninguém. */
export function montarAtencao({
  agora, lista, feedbacks, nomeConversa, nomeVendedor, lojaAberta, alguemDisponivel,
}: {
  agora: number;
  lista: { c: ConversaPainel; a: AtendimentoPainel }[];
  feedbacks: Feedback[];
  nomeConversa: (conversaId: string | null | undefined) => string;
  nomeVendedor: (membroId: string | null) => string;
  lojaAberta: boolean;
  alguemDisponivel: boolean;
}): ItemAtencao[] {
  const itens: ItemAtencao[] = [];

  for (const f of feedbacks) {
    if (f.lido_em) continue;
    const tipo = f.detalhes?.tipo ?? '';
    if (tipo === 'elogio') continue;
    const ruim = tipo === 'reclamacao' || tipo === 'critica';
    const cliente = nomeConversa(f.detalhes?.conversa_id);
    itens.push({
      chave: `feedback-${f.id}`,
      nivel: ruim ? 'perigo' : 'info',
      titulo: tipo === 'reclamacao' ? 'Reclamação' : tipo === 'critica' ? 'Crítica' : 'Sugestão',
      texto: `${cliente}: “${(f.detalhes?.texto ?? '').trim().slice(0, 160)}”`,
      minutos: minutosDesde(f.criado_em, agora),
      conversaId: f.detalhes?.conversa_id ?? undefined,
      alertaId: f.id,
      acao: 'Abrir a conversa',
    });
  }

  const fila = lista.filter((x) => x.a.status === 'fila' || x.a.status === 'fora_expediente');
  if (lojaAberta && fila.length > 0 && !alguemDisponivel) {
    itens.push({
      chave: 'ninguem-disponivel',
      nivel: 'perigo',
      titulo: 'Ninguém disponível',
      texto: `${fila.length === 1 ? '1 cliente está' : `${fila.length} clientes estão`} na fila e nenhum vendedor está disponível agora.`,
      minutos: Math.max(...fila.map((x) => minutosDesde(x.a.chegou_em, agora))),
      conversaId: fila[0]?.c.id,
      acao: 'Abrir para transferir',
    });
  }

  for (const { c, a } of lista) {
    if (estaAtrasada(a, agora)) {
      itens.push({
        chave: `atraso-${c.id}`,
        nivel: 'perigo',
        titulo: 'Prazo estourado',
        texto: `${nomeConversa(c.id)} ainda não teve resposta de ${nomeVendedor(a.responsavel_id)}.`,
        minutos: minutosDesde(c.ultima_mensagem_em ?? a.chegou_em, agora),
        conversaId: c.id,
        acao: 'Abrir para transferir',
      });
      continue;
    }
    if (a.status === 'fila' && minutosDesde(a.chegou_em, agora) >= LIMITE_FILA_MIN) {
      const min = minutosDesde(a.chegou_em, agora);
      itens.push({ chave: `fila-${c.id}`, nivel: 'aviso', titulo: 'Esperando na fila', texto: `${nomeConversa(c.id)} está na fila há ${tempo(min)}.`, minutos: min, conversaId: c.id, acao: 'Abrir a conversa' });
      continue;
    }
    if (a.status === 'em_atendimento' && c.ultima_origem === 'cliente' && minutosDesde(c.ultima_mensagem_em, agora) >= LIMITE_RESPOSTA_MIN) {
      const min = minutosDesde(c.ultima_mensagem_em, agora);
      itens.push({
        chave: `resposta-${c.id}`, nivel: 'aviso', titulo: 'Cliente sem resposta',
        texto: `${nomeConversa(c.id)} espera ${nomeVendedor(a.responsavel_id)} responder há ${tempo(min)}.`, minutos: min, conversaId: c.id, acao: 'Abrir a conversa',
      });
    }
  }

  return itens.sort((p, q) => ORDEM[p.nivel] - ORDEM[q.nivel] || q.minutos - p.minutos);
}

/** Frase da faixa do topo. */
export function fraseDoMomento(primeiroNome: string, itens: ItemAtencao[]) {
  const nome = primeiroNome ? `${primeiroNome}, ` : '';
  const perigo = itens.filter((i) => i.nivel === 'perigo').length;
  const aviso = itens.filter((i) => i.nivel === 'aviso').length;
  if (perigo > 0) return { nivel: 'perigo' as const, texto: `${nome}atenção: ${perigo === 1 ? '1 situação precisa' : `${perigo} situações precisam`} de você agora.` };
  if (aviso > 0) return { nivel: 'aviso' as const, texto: `${nome}fique de olho: ${aviso === 1 ? '1 cliente esperando' : `${aviso} clientes esperando`} além do normal.` };
  return { nivel: 'ok' as const, texto: `Tudo sob controle${primeiroNome ? `, ${primeiroNome}` : ''}. Ninguém esperando além do normal.` };
}

/** Média em minutos da chegada até a primeira resposta; null se ninguém foi respondido ainda. */
export function mediaPrimeiraResposta(atendimentos: { chegou_em: string; primeira_resposta_em: string | null }[]) {
  const tempos = atendimentos.filter((a) => a.primeira_resposta_em)
    .map((a) => Math.max(0, (new Date(a.primeira_resposta_em as string).getTime() - new Date(a.chegou_em).getTime()) / 60000));
  return tempos.length ? Math.round(tempos.reduce((s, t) => s + t, 0) / tempos.length) : null;
}
