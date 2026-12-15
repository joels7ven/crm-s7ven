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

/** Rótulo de quem escreveu o balão. A IA (automação) aparece com o nome que a empresa escolheu (ex.: "Atendimento EP"). */
export function rotuloAutor(origem: Origem, nomeIa: string | null | undefined, nomeVendedor?: string | null): string {
  if (origem === 'vendedor') return nomeVendedor?.trim() || 'Vendedor';
  if (origem === 'automacao' && nomeIa?.trim()) return nomeIa.trim();
  return ROTULO_ORIGEM[origem];
}

/** Tira "*Nome:*" do começo do texto quando bate com o autor do balão (o nome já aparece no topo). */
export function tirarAssinatura(texto: string | null | undefined, autor: string | null | undefined): string {
  if (!texto) return '';
  const m = /^\*([^*\n]{1,80}):\*\r?\n/.exec(texto);
  if (!m || !autor) return texto;
  const igual = (a: string) => a.normalize('NFC').trim().toLocaleLowerCase('pt-BR');
  return igual(m[1] ?? '') === igual(autor) ? texto.slice(m[0].length) : texto;
}

/** Como a mensagem chega ao cliente: "*Nome:*" + quebra de linha + texto. Sem nome ou com assinatura desligada, só o texto. */
export function previaAssinatura(nome: string | null | undefined, assinar: boolean): string | null {
  const limpo = (nome ?? '').replace(/\*/g, '').trim();
  return assinar && limpo ? `*${limpo}:*` : null;
}

export type RespostaRapida = { id: string; atalho: string; texto: string };

/** "/entr" → respostas cujo atalho começa (ou contém) o termo. Sem barra no início, nada. */
export function sugerirRespostas(texto: string, lista: RespostaRapida[], max = 6): RespostaRapida[] {
  const m = /^\/([a-z0-9-]*)$/i.exec(texto.trim());
  if (!m) return [];
  const termo = (m[1] ?? '').toLowerCase();
  const comeca = lista.filter((r) => r.atalho.startsWith(termo));
  const contem = lista.filter((r) => !r.atalho.startsWith(termo) && r.atalho.includes(termo));
  return [...comeca, ...contem].slice(0, max);
}

/** Troca {{nome}} pelo primeiro nome do cliente (ou tira o espaço sobrando quando não há nome). */
export function aplicarResposta(texto: string, nomeCliente: string | null | undefined): string {
  const primeiro = (nomeCliente ?? '').trim().split(/\s+/)[0] ?? '';
  const valido = primeiro && !/^\+?\d/.test(primeiro) ? primeiro : '';
  return texto.replace(/\s?\{\{\s*nome\s*\}\}/gi, (s) => (valido ? (s.startsWith(' ') ? ` ${valido}` : valido) : ''));
}
