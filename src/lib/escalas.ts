// Apoio das telas de expediente, escalas, presença e atendimentos (P2). Funções puras, testadas em escalas.test.ts.
// O horário de verdade vem sempre do banco (status_expediente, R-28); aqui só se monta e se descreve.

export const DIAS_SEMANA = [
  { dia: 1, curto: 'Seg', nome: 'Segunda' },
  { dia: 2, curto: 'Ter', nome: 'Terça' },
  { dia: 3, curto: 'Qua', nome: 'Quarta' },
  { dia: 4, curto: 'Qui', nome: 'Quinta' },
  { dia: 5, curto: 'Sex', nome: 'Sexta' },
  { dia: 6, curto: 'Sáb', nome: 'Sábado' },
  { dia: 7, curto: 'Dom', nome: 'Domingo' },
] as const;

export type Intervalo = { inicio: string; fim: string };
export type LinhaDia = { dia: number; ativo: boolean; abre: string; fecha: string; intervalos: Intervalo[] };

/** "07:00:00" → "07:00". */
export function hhmm(hora: string | null | undefined): string {
  return (hora ?? '').slice(0, 5);
}

function minutos(hora: string): number | null {
  const m = /^([01]\d|2[0-4]):([0-5]\d)$/.exec(hora);
  if (!m) return null;
  const total = Number(m[1]) * 60 + Number(m[2]);
  return total > 24 * 60 ? null : total;
}

/** Erro em português ou null se o horário faz sentido. */
export function validarJanela(inicio: string, fim: string): string | null {
  const a = minutos(inicio);
  const b = minutos(fim);
  if (a === null || b === null) return 'Use o formato 07:00.';
  if (b <= a) return 'O fim precisa ser depois do início.';
  return null;
}

/** Valida a semana inteira (dias ativos e intervalos dentro da jornada). */
export function validarSemana(linhas: LinhaDia[]): string | null {
  for (const l of linhas) {
    if (!l.ativo) continue;
    const nome = DIAS_SEMANA.find((d) => d.dia === l.dia)?.nome ?? `Dia ${l.dia}`;
    const erro = validarJanela(l.abre, l.fecha);
    if (erro) return `${nome}: ${erro}`;
    for (const i of l.intervalos) {
      const e = validarJanela(i.inicio, i.fim);
      if (e) return `${nome}, intervalo: ${e}`;
      if ((minutos(i.inicio) ?? 0) < (minutos(l.abre) ?? 0) || (minutos(i.fim) ?? 0) > (minutos(l.fecha) ?? 0)) {
        return `${nome}: o intervalo precisa ficar dentro da jornada.`;
      }
    }
  }
  return null;
}

/** Linhas da tela → lista para `salvar_expediente` (dia ausente = fechado). */
export function paraExpediente(linhas: LinhaDia[]): { dia: number; abre: string; fecha: string }[] {
  return linhas.filter((l) => l.ativo).map((l) => ({ dia: l.dia, abre: l.abre, fecha: l.fecha }));
}

/** Linhas da tela → lista para `salvar_escala` (entrada/saída + intervalos). */
export function paraEscala(linhas: LinhaDia[]): { dia: number; entrada: string; saida: string; intervalos: Intervalo[] }[] {
  return linhas.filter((l) => l.ativo).map((l) => ({ dia: l.dia, entrada: l.abre, saida: l.fecha, intervalos: l.intervalos }));
}

/** Semana vazia (todos fechados) ou preenchida a partir das linhas do banco. */
export function semana(
  registros: { dia_semana: number; abre: string; fecha: string }[] = [],
  intervalos: { dia_semana: number; inicio: string; fim: string }[] = [],
): LinhaDia[] {
  return DIAS_SEMANA.map(({ dia }) => {
    const r = registros.find((x) => x.dia_semana === dia);
    return {
      dia,
      ativo: Boolean(r),
      abre: r ? hhmm(r.abre) : '07:00',
      fecha: r ? hhmm(r.fecha) : '18:00',
      intervalos: intervalos.filter((i) => i.dia_semana === dia).map((i) => ({ inicio: hhmm(i.inicio), fim: hhmm(i.fim) })),
    };
  });
}

/** Texto curto de um feriado: "13/05" ou "Páscoa −2 dias". */
export function descreverFeriado(f: { mes: number | null; dia: number | null; pascoa_offset: number | null }): string {
  if (f.mes && f.dia) return `${String(f.dia).padStart(2, '0')}/${String(f.mes).padStart(2, '0')}`;
  const n = f.pascoa_offset ?? 0;
  if (n === 0) return 'Domingo de Páscoa';
  return `Páscoa ${n > 0 ? '+' : '−'}${Math.abs(n)} dias`;
}

/** Feriados nacionais do Brasil (fixos e móveis), para o botão "Adicionar nacionais". */
export const FERIADOS_NACIONAIS: { nome: string; mes?: number; dia?: number; pascoa_offset?: number }[] = [
  { nome: 'Confraternização Universal', mes: 1, dia: 1 },
  { nome: 'Carnaval (segunda)', pascoa_offset: -48 },
  { nome: 'Carnaval (terça)', pascoa_offset: -47 },
  { nome: 'Sexta-feira Santa', pascoa_offset: -2 },
  { nome: 'Tiradentes', mes: 4, dia: 21 },
  { nome: 'Dia do Trabalho', mes: 5, dia: 1 },
  { nome: 'Corpus Christi', pascoa_offset: 60 },
  { nome: 'Independência', mes: 9, dia: 7 },
  { nome: 'Nossa Senhora Aparecida', mes: 10, dia: 12 },
  { nome: 'Finados', mes: 11, dia: 2 },
  { nome: 'Proclamação da República', mes: 11, dia: 15 },
  { nome: 'Consciência Negra', mes: 11, dia: 20 },
  { nome: 'Natal', mes: 12, dia: 25 },
];

export type StatusExpediente = {
  aberta: boolean;
  motivo: 'aberta' | 'fora_do_horario' | 'feriado' | 'sem_expediente';
  feriado: string | null;
  fecha_em: string | null;
  proxima_abertura: string | null;
  distribuindo?: boolean;
};

/** "Aberta até 18:00" / "Fechada · feriado (Natal) · abre sex 07:00". */
export function descreverExpediente(s: StatusExpediente | null, fuso: string): string {
  if (!s) return '';
  const hora = (iso: string) => new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(new Date(iso));
  const diaHora = (iso: string) => {
    const d = new Date(iso);
    const dia = new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, weekday: 'short' }).format(d).replace('.', '');
    return `${dia} ${hora(iso)}`;
  };
  if (s.aberta) return s.fecha_em ? `Aberta até ${hora(s.fecha_em)}` : 'Aberta';
  const motivo = s.motivo === 'feriado' ? ` · feriado${s.feriado ? ` (${s.feriado})` : ''}` : '';
  return `Fechada${motivo}${s.proxima_abertura ? ` · abre ${diaHora(s.proxima_abertura)}` : ''}`;
}

export type StatusAtendimento = 'fila' | 'fora_expediente' | 'em_atendimento' | 'aguardando_cliente' | 'finalizado';

export const ROTULO_ATENDIMENTO: Record<StatusAtendimento, string> = {
  fila: 'Na fila',
  fora_expediente: 'Fora do expediente',
  em_atendimento: 'Em atendimento',
  aguardando_cliente: 'Aguardando cliente',
  finalizado: 'Encerrado',
};

export type EstadoPresenca = 'disponivel' | 'externo' | 'pausa' | 'offline';

/** Estado mostrado no botão de presença, a partir da linha de `presencas`. */
export function estadoPresenca(
  p: { online: boolean; modo: 'disponivel' | 'externo'; pausa_ate: string | null } | null,
  agora: Date = new Date(),
): EstadoPresenca {
  if (!p || !p.online) return 'offline';
  if (p.pausa_ate && new Date(p.pausa_ate).getTime() > agora.getTime()) return 'pausa';
  return p.modo;
}

export const ROTULO_PRESENCA: Record<EstadoPresenca, string> = {
  disponivel: 'Disponível',
  externo: 'Externo · só meus clientes',
  pausa: 'Em pausa',
  offline: 'Offline',
};

/** "faltam 3 min" / "atrasado 2 min" para o prazo da primeira resposta (R-25). */
export function textoPrazo(prazo: string | null, agora: Date = new Date()): { texto: string; atrasado: boolean } | null {
  if (!prazo) return null;
  const seg = Math.round((new Date(prazo).getTime() - agora.getTime()) / 1000);
  const min = Math.max(1, Math.ceil(Math.abs(seg) / 60));
  return seg >= 0 ? { texto: `responder em ${min} min`, atrasado: false } : { texto: `atrasado ${min} min`, atrasado: true };
}
