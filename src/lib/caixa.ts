// Apoio da caixa espelho (P1). Funções puras, testadas em caixa.test.ts.

export type Origem = 'cliente' | 'celular' | 'automacao' | 'vendedor';

export const ROTULO_ORIGEM: Record<Origem, string> = {
  cliente: 'Cliente',
  celular: 'Resposta pelo celular',
  automacao: 'Automação',
  vendedor: 'Vendedor',
};

/** "556599627715" → "+55 (65) 99962-7715". Outros formatos voltam como vieram. */
export function formatarTelefone(telefone: string | null | undefined): string {
  if (!telefone) return '';
  const m = /^55(\d{2})(\d{4,5})(\d{4})$/.exec(telefone);
  return m ? `+55 (${m[1]}) ${m[2]}-${m[3]}` : `+${telefone}`;
}

export function nomeDoContato(c: { nome?: string | null; nome_whatsapp?: string | null; telefone?: string | null } | null | undefined): string {
  if (!c) return 'Contato';
  return c.nome?.trim() || c.nome_whatsapp?.trim() || formatarTelefone(c.telefone) || 'Contato sem número';
}

/** Data/hora no fuso da empresa (R-29). Hoje mostra só a hora; outros dias, dia/mês e hora. */
export function formatarMomento(iso: string | null | undefined, fuso: string, agora: Date = new Date()): string {
  if (!iso) return '';
  const data = new Date(iso);
  if (Number.isNaN(data.getTime())) return '';
  const dia = (d: Date) => new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, dateStyle: 'short' }).format(d);
  const hora = new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(data);
  if (dia(data) === dia(agora)) return hora;
  const curto = new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, day: '2-digit', month: '2-digit' }).format(data);
  return `${curto} ${hora}`;
}

/** Tempo desde o último evento do canal, para a saúde no painel S7ven. */
export function situacaoCanal(
  c: { ativo: boolean; ultimo_evento_em: string | null; status_sessao: string | null },
  agora: Date = new Date(),
): { nivel: 'ok' | 'atencao' | 'erro' | 'desligado'; texto: string } {
  if (!c.ativo) return { nivel: 'desligado', texto: 'Desativado' };
  if (c.status_sessao && !['WORKING'].includes(c.status_sessao.toUpperCase())) {
    return { nivel: 'erro', texto: `Sessão ${c.status_sessao}` };
  }
  if (!c.ultimo_evento_em) return { nivel: 'atencao', texto: 'Nenhum evento recebido ainda' };
  const minutos = Math.floor((agora.getTime() - new Date(c.ultimo_evento_em).getTime()) / 60000);
  if (minutos < 60) return { nivel: 'ok', texto: minutos <= 1 ? 'Evento há menos de 1 min' : `Último evento há ${minutos} min` };
  const horas = Math.floor(minutos / 60);
  return { nivel: horas >= 12 ? 'erro' : 'atencao', texto: `Sem eventos há ${horas} h` };
}
