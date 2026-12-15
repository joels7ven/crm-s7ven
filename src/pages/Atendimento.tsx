import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import {
  ROTULO_ATENDIMENTO, ROTULO_PRESENCA, estadoPresenca, textoPrazo,
  type EstadoPresenca, type StatusAtendimento,
} from '../lib/escalas';
import { mensagemDeErro } from '../lib/texto';
import { REDES, ehRede } from './IconeRede';
import { avisar } from '../lib/notificacoes';
import { EnsaioMassa } from './EnsaioMassa';
import { aplicarResposta, sugerirRespostas, type RespostaRapida } from '../lib/caixa';

export type Atendimento = {
  id: string;
  conversa_id: string;
  status: StatusAtendimento;
  responsavel_id: string | null;
  versao: number;
  prioridade: number;
  chegou_em: string;
  prazo_resposta_em: string | null;
  resposta_atribuicao_em: string | null;
};
export const CAMPOS_ATENDIMENTO = 'id, conversa_id, status, responsavel_id, versao, prioridade, chegou_em, prazo_resposta_em, resposta_atribuicao_em';

type Presenca = { online: boolean; modo: 'disponivel' | 'externo'; pausa_ate: string | null };

/** Botão de presença do vendedor + sinal a cada 30 s enquanto a tela estiver aberta (R-20, R-27). */
export function PresencaVendedor({ empresaId, membroId }: { empresaId: string; membroId: string }) {
  const [presenca, setPresenca] = useState<Presenca | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [agora, setAgora] = useState(() => new Date());
  const estado = estadoPresenca(presenca, agora);

  useEffect(() => {
    let ativo = true;
    supabase.from('presencas').select('online, modo, pausa_ate').eq('membro_id', membroId).maybeSingle().then(
      ({ data }) => {
        if (ativo) setPresenca((data as Presenca | null) ?? null);
      },
      () => undefined,
    );
    return () => {
      ativo = false;
    };
  }, [membroId]);

  // Sinal de vida: sem sinal por 90 s, o banco considera offline e não distribui.
  useEffect(() => {
    if (!presenca?.online) return;
    const enviar = () => {
      setAgora(new Date());
      void supabase.rpc('sinal_presenca', { p_empresa: empresaId }).then(() => undefined, () => undefined);
    };
    enviar();
    const id = window.setInterval(enviar, 30000);
    return () => window.clearInterval(id);
  }, [empresaId, presenca?.online]);

  async function mudar(novo: EstadoPresenca, pausaMin?: number) {
    setErro(null);
    try {
      const { data, error } = await supabase.rpc('definir_presenca', {
        p_empresa: empresaId, p_estado: novo, p_pausa_min: pausaMin ?? null, p_motivo: null,
      });
      if (error) setErro(mensagemDeErro(error));
      else {
        setPresenca(data as Presenca);
        setAgora(new Date());
      }
    } catch {
      setErro('Não foi possível mudar sua disponibilidade.');
    }
  }

  return (
    <div className={`presenca presenca-${estado}`} aria-label="Minha disponibilidade">
      <span className={`ponto ponto-${estado}`} aria-hidden="true" />
      <label>
        <span className="sr">Disponibilidade</span>
        <select value={estado} onChange={(e) => {
          const v = e.target.value as EstadoPresenca;
          void mudar(v, v === 'pausa' ? 15 : undefined);
        }}>
          {(['disponivel', 'externo', 'pausa', 'offline'] as EstadoPresenca[]).map((e) => (
            <option key={e} value={e}>{e === 'pausa' ? 'Pausa de 15 min' : ROTULO_PRESENCA[e]}</option>
          ))}
        </select>
      </label>
      {erro && <span role="alert" className="erro">{erro}</span>}
    </div>
  );
}

/** Situação e prazo do atendimento, em uma linha embaixo do nome do cliente. */
export function LinhaAtendimento({ atendimento, membroId, vendedores, fuso }: {
  atendimento: Atendimento | null; membroId: string | null; vendedores: { id: string; nome: string }[]; fuso: string;
}) {
  const [agora, setAgora] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setAgora(new Date()), 15000);
    return () => window.clearInterval(id);
  }, []);
  if (!atendimento) return <span className="discreto">Sem atendimento aberto</span>;
  const responsavel = vendedores.find((v) => v.id === atendimento.responsavel_id)?.nome;
  const meu = atendimento.responsavel_id !== null && atendimento.responsavel_id === membroId;
  const prazo = atendimento.status === 'em_atendimento' && !atendimento.resposta_atribuicao_em ? textoPrazo(atendimento.prazo_resposta_em, agora) : null;
  const hora = new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(new Date(atendimento.chegou_em));
  return (
    <span className="linha-atendimento">
      <span className={`etiqueta status-${atendimento.status}`}>{ROTULO_ATENDIMENTO[atendimento.status]}</span>
      {responsavel && <span>com <strong>{meu ? 'você' : responsavel}</strong></span>}
      <span className="discreto">chegou às {hora}</span>
      {prazo && <span className={`prazo ${prazo.atrasado ? 'atrasado' : ''}`}>{prazo.texto}</span>}
      {atendimento.prioridade > 0 && <span className="etiqueta prioridade">prioridade {atendimento.prioridade}</span>}
    </span>
  );
}

/** Botões do topo da conversa: Aguardando cliente, Transferir e Finalizar (versão conferida no banco, R-24). */
export function AcoesAtendimento({
  atendimento, souGestao, membroId, vendedores, onMudou,
}: {
  atendimento: Atendimento | null;
  souGestao: boolean;
  membroId: string | null;
  vendedores: { id: string; nome: string }[];
  onMudou: () => void;
}) {
  const [destino, setDestino] = useState('');
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const [confirmar, setConfirmar] = useState(false);
  const [transferindo, setTransferindo] = useState(false);

  if (!atendimento || atendimento.status === 'finalizado') return null;
  const meu = atendimento.responsavel_id !== null && atendimento.responsavel_id === membroId;
  if (!(souGestao || meu)) return null;
  const emAndamento = atendimento.status === 'em_atendimento' || atendimento.status === 'aguardando_cliente';

  async function executar(promessa: PromiseLike<{ error: unknown }>, ok: string) {
    setOcupado(true);
    setAviso(null);
    try {
      const { error } = await promessa;
      setAviso(error ? { tipo: 'erro', texto: mensagemDeErro(error) } : { tipo: 'ok', texto: ok });
      if (!error) { setDestino(''); setTransferindo(false); setConfirmar(false); }
    } catch {
      setAviso({ tipo: 'erro', texto: 'Não foi possível concluir. Tente de novo.' });
    } finally {
      setOcupado(false);
      onMudou();
    }
  }
  const a = atendimento;

  return (
    <div className="acoes-atendimento">
      {emAndamento && (
        <button className={`secundario ${a.status === 'aguardando_cliente' ? 'ligado' : ''}`} disabled={ocupado} aria-pressed={a.status === 'aguardando_cliente'}
          title={a.status === 'aguardando_cliente' ? 'Volta a ocupar sua vaga' : 'Não ocupa sua vaga. Volta sozinha quando o cliente responder.'}
          onClick={() => void executar(supabase.rpc('definir_aguardando', { p_atendimento: a.id, p_versao: a.versao, p_aguardando: a.status !== 'aguardando_cliente' }),
            a.status === 'aguardando_cliente' ? 'Atendimento retomado.' : 'Aguardando o cliente.')}>
          {a.status === 'aguardando_cliente' ? 'Retomar atendimento' : 'Aguardando cliente'}
        </button>
      )}
      <div className="pop-ancora">
        <button className="secundario" disabled={ocupado} aria-expanded={transferindo} onClick={() => setTransferindo((t) => !t)}>Transferir</button>
        {transferindo && (
          <div className="pop-caixa" role="dialog" aria-label="Transferir atendimento">
            <label>
              Para quem
              <select value={destino} onChange={(e) => setDestino(e.target.value)}>
                <option value="">Próximo disponível</option>
                {vendedores.filter((v) => v.id !== a.responsavel_id).map((v) => <option key={v.id} value={v.id}>{v.nome}</option>)}
              </select>
            </label>
            <button disabled={ocupado} onClick={() => void executar(
              supabase.rpc('transferir_atendimento', { p_atendimento: a.id, p_versao: a.versao, p_para: destino || null }), 'Atendimento transferido.')}>
              Transferir agora
            </button>
          </div>
        )}
      </div>
      {a.responsavel_id && (confirmar
        ? <button className="perigo" disabled={ocupado} onClick={() => void executar(
          supabase.rpc('finalizar_atendimento', { p_atendimento: a.id, p_versao: a.versao }), 'Atendimento finalizado.')}>Confirmar finalizar</button>
        : <button disabled={ocupado} onClick={() => setConfirmar(true)}>Finalizar</button>)}
      {aviso && <span role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso discreto'}>{aviso.texto}</span>}
    </div>
  );
}

type Alerta = { id: number; tipo: 'atraso_primeira_resposta' | 'mencao' | 'fila_sem_vendedor'; membro_id: string | null; criado_em: string; detalhes: { autor_membro_id?: string; previa?: string; chegou_em?: string } };

/** Avisos: atrasos de primeira resposta para a gestão (R-25) e @menções para quem foi mencionado. O banco filtra quem vê o quê. */
export function AlertasGestao({ empresaId, vendedores, fuso }: { empresaId: string; vendedores: { id: string; nome: string }[]; fuso: string }) {
  const [alertas, setAlertas] = useState<Alerta[]>([]);
  const [versao, setVersao] = useState(0);

  useEffect(() => {
    let ativo = true;
    supabase.from('alertas').select('id, tipo, membro_id, criado_em, detalhes').eq('empresa_id', empresaId).is('lido_em', null)
      .order('criado_em', { ascending: false }).limit(50).then(
        ({ data }) => {
          if (ativo) setAlertas((data ?? []) as Alerta[]);
        },
        () => undefined,
      );
    const canal = supabase.channel(`alertas-${empresaId}`)
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'alertas', filter: `empresa_id=eq.${empresaId}` }, (mudanca) => {
        const a = mudanca.new as Alerta;
        if (a?.id) {
          avisar({
            id: `alerta-${a.id}`,
            tipo: a.tipo === 'mencao' ? 'mencao' : 'alerta',
            titulo: a.tipo === 'mencao' ? 'Você foi mencionado' : a.tipo === 'fila_sem_vendedor' ? 'Cliente na fila sem vendedor' : 'Atraso na primeira resposta',
            texto: a.tipo === 'mencao' ? (a.detalhes?.previa ?? 'Nova nota interna') : 'Abra os avisos na Caixa para ver.',
            conversaId: (a.detalhes as { conversa_id?: string } | undefined)?.conversa_id,
          });
        }
        setVersao((v) => v + 1);
      })
      .on('postgres_changes', { event: 'UPDATE', schema: 'public', table: 'alertas', filter: `empresa_id=eq.${empresaId}` }, () => setVersao((v) => v + 1))
      .subscribe();
    return () => {
      ativo = false;
      void supabase.removeChannel(canal);
    };
  }, [empresaId, versao]);

  if (alertas.length === 0) return null;
  const hora = (iso: string) => new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(new Date(iso));
  return (
    <details className="alertas" open>
      <summary>⚠ {alertas.length === 1 ? '1 aviso' : `${alertas.length} avisos`}</summary>
      <ul>
        {alertas.map((a) => (
          <li key={a.id} className="linha">
            <span>
              {hora(a.criado_em)} ·{' '}
              {a.tipo === 'mencao'
                ? `${vendedores.find((v) => v.id === a.detalhes.autor_membro_id)?.nome ?? 'Alguém'} mencionou ${vendedores.find((v) => v.id === a.membro_id)?.nome ?? 'você'}: “${a.detalhes.previa ?? ''}”`
                : a.tipo === 'fila_sem_vendedor'
                  ? `Cliente na fila desde ${a.detalhes.chegou_em ? hora(a.detalhes.chegou_em) : '?'} sem vendedor disponível. Abra "Na fila" e transfira para alguém.`
                  : `${vendedores.find((v) => v.id === a.membro_id)?.nome ?? 'Vendedor'} passou do prazo da primeira resposta`}
            </span>
            <button className="link" onClick={() => void supabase.rpc('marcar_alerta_lido', { p_alerta: a.id }).then(() => setVersao((v) => v + 1), () => undefined)}>
              Marcar como visto
            </button>
          </li>
        ))}
      </ul>
    </details>
  );
}

export type Envio = {
  id: string;
  conversa_id: string;
  autor_membro_id: string;
  texto: string;
  status: 'pendente' | 'enviando' | 'enviado' | 'falhou' | 'bloqueado' | 'descartado';
  erro: string | null;
  criado_em: string;
};
export const CAMPOS_ENVIO = 'id, conversa_id, autor_membro_id, texto, status, erro, criado_em';

export type Nota = { id: string; conversa_id: string; autor_membro_id: string; texto: string; mencoes: string[]; criado_em: string };
export const CAMPOS_NOTA = 'id, conversa_id, autor_membro_id, texto, mencoes, criado_em';

export const ROTULO_ENVIO: Record<Envio['status'], string> = {
  pendente: 'na fila de envio',
  enviando: 'enviando…',
  enviado: 'enviado',
  falhou: 'não enviado',
  bloqueado: 'bloqueado: o atendimento mudou de responsável',
  descartado: 'levada de volta para edição',
};

/** Dispara a entrega de um envio já gravado no banco (a função confere tudo de novo). */
export async function entregar(envioId: string): Promise<string | null> {
  try {
    const { data, error } = await supabase.functions.invoke('enviar-mensagem', { body: { envio_id: envioId } });
    if (error) {
      const corpo = await (error as { context?: Response }).context?.json?.().catch(() => null);
      return (corpo as { erro?: string } | null)?.erro ?? 'Não foi possível enviar. Tente reenviar.';
    }
    return (data as { ok?: boolean; erro?: string })?.ok === false ? ((data as { erro?: string }).erro ?? 'Falha no envio.') : null;
  } catch {
    return 'Sem conexão. Tente reenviar.';
  }
}

export async function reenviar(envioId: string): Promise<string | null> {
  const { data, error } = await supabase.rpc('reenviar_mensagem', { p_envio: envioId });
  if (error) return mensagemDeErro(error);
  if ((data as { status?: string })?.status !== 'pendente') return null;
  return entregar(envioId);
}

/** Tira a mensagem que falhou da conversa e devolve o texto para a caixa de edição. */
export async function editarEnvio(envio: Envio): Promise<string | null> {
  const { error } = await supabase.rpc('descartar_envio', { p_envio: envio.id });
  if (error) return mensagemDeErro(error);
  gravarRascunho(`cc-rascunho-${envio.conversa_id}`, envio.texto);
  return null;
}

function lerRascunho(chave: string): string {
  try {
    return window.localStorage.getItem(chave) ?? '';
  } catch {
    return '';
  }
}
function gravarRascunho(chave: string, texto: string) {
  try {
    if (texto) window.localStorage.setItem(chave, texto);
    else window.localStorage.removeItem(chave);
  } catch {
    /* sem armazenamento: o rascunho fica só na tela */
  }
}

/** Caixa de texto da conversa: mensagem ao cliente (só o responsável, R-24) ou nota interna com @menção (R-13). */
export function Compositor({
  conversaId, atendimento, membroId, equipe, onMudou, respostas = [], nomeCliente, assinatura,
}: {
  conversaId: string;
  atendimento: Atendimento | null;
  membroId: string | null;
  equipe: { id: string; nome: string }[];
  onMudou: () => void;
  respostas?: RespostaRapida[];
  nomeCliente?: string | null;
  assinatura?: string | null;
}) {
  const chaveRascunho = `cc-rascunho-${conversaId}`;
  const meu = Boolean(atendimento?.responsavel_id && atendimento.responsavel_id === membroId
    && (atendimento.status === 'em_atendimento' || atendimento.status === 'aguardando_cliente'));
  const [modo, setModo] = useState<'mensagem' | 'nota'>('mensagem');
  const [texto, setTexto] = useState(() => lerRascunho(chaveRascunho));
  const [mencoes, setMencoes] = useState<string[]>([]);
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const responsavel = equipe.find((m) => m.id === atendimento?.responsavel_id)?.nome;
  const bloqueado = modo === 'mensagem' && !meu;
  const sugestoes = modo === 'mensagem' ? sugerirRespostas(texto, respostas) : [];
  const [escolhida, setEscolhida] = useState(0);
  const usar = (r: RespostaRapida) => { mudarTexto(aplicarResposta(r.texto, nomeCliente)); setEscolhida(0); };

  function mudarTexto(v: string) {
    setTexto(v);
    if (modo === 'mensagem') gravarRascunho(chaveRascunho, v);
  }

  async function enviar() {
    const conteudo = texto.trim();
    if (!conteudo || ocupado) return;
    setOcupado(true);
    setErro(null);
    try {
      if (modo === 'nota') {
        const { error } = await supabase.rpc('criar_nota', { p_conversa: conversaId, p_texto: conteudo, p_mencoes: mencoes });
        if (error) return setErro(mensagemDeErro(error));
        setTexto('');
        setMencoes([]);
        return;
      }
      if (!atendimento) return;
      const { data, error } = await supabase.rpc('enviar_mensagem', {
        p_atendimento: atendimento.id, p_versao: atendimento.versao, p_texto: conteudo, p_chave: crypto.randomUUID(),
      });
      if (error) return setErro(mensagemDeErro(error));
      setTexto('');
      gravarRascunho(chaveRascunho, '');
      const falha = await entregar((data as { envio_id: string }).envio_id);
      if (falha) setErro(falha);
    } finally {
      setOcupado(false);
      onMudou();
    }
  }

  return (
    <div className={`compositor ${modo === 'nota' ? 'nota' : ''}`}>
      <div className="compositor-topo">
        <div className="abas" role="tablist" aria-label="Tipo de texto">
          <button role="tab" aria-selected={modo === 'mensagem'} className={`aba ${modo === 'mensagem' ? 'ativo' : ''}`} onClick={() => setModo('mensagem')}>Mensagem ao cliente</button>
          <button role="tab" aria-selected={modo === 'nota'} className={`aba ${modo === 'nota' ? 'ativo' : ''}`} onClick={() => setModo('nota')}>Nota interna</button>
        </div>
        {modo === 'mensagem' && assinatura && <span className="discreto">O cliente vê: <strong>{assinatura}</strong> + sua mensagem</span>}
        {modo === 'nota' && <span className="discreto">Só a equipe vê. O cliente não recebe.</span>}
      </div>
      {modo === 'mensagem' && respostas.length > 0 && (
        <div className="atalhos" aria-label="Respostas rápidas">
          {respostas.slice(0, 6).map((r) => (
            <button key={r.id} type="button" className="atalho" title={r.texto} onClick={() => usar(r)}>/{r.atalho}</button>
          ))}
        </div>
      )}
      {sugestoes.length > 0 && (
        <ul className="sugestoes" role="listbox" aria-label="Respostas rápidas">
          {sugestoes.map((r, i) => (
            <li key={r.id} role="option" aria-selected={i === escolhida}>
              <button type="button" className={i === escolhida ? 'ativo' : ''} onMouseDown={(e) => { e.preventDefault(); usar(r); }}>
                <strong>/{r.atalho}</strong> <span className="discreto">{r.texto}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
      {bloqueado && (
        <p className="bloqueio" role="status">
          {responsavel ? `Esta conversa está com ${responsavel}.` : 'Esta conversa não está com você.'} O envio está bloqueado; seu rascunho fica guardado.
        </p>
      )}
      <textarea
        aria-label={modo === 'nota' ? 'Nota interna (não vai para o cliente)' : 'Mensagem ao cliente'}
        placeholder={modo === 'nota' ? 'Nota para a equipe. O cliente não vê.' : 'Escreva a resposta… (Enter envia, Shift+Enter quebra linha, / para respostas rápidas)'}
        value={texto}
        onChange={(e) => mudarTexto(e.target.value)}
        onKeyDown={(e) => {
          if (sugestoes.length > 0) {
            if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
              e.preventDefault();
              setEscolhida((i) => (i + (e.key === 'ArrowDown' ? 1 : sugestoes.length - 1)) % sugestoes.length);
              return;
            }
            if (e.key === 'Enter' || e.key === 'Tab') {
              e.preventDefault();
              const r = sugestoes[Math.min(escolhida, sugestoes.length - 1)];
              if (r) usar(r);
              return;
            }
          }
          if (e.key === 'Enter' && !e.shiftKey) {
            e.preventDefault();
            if (!bloqueado) void enviar();
          }
        }}
      />
      {modo === 'nota' && (
        <div className="mencoes" aria-label="Mencionar">
          <span className="discreto">Avisar:</span>
          {equipe.filter((m) => m.id !== membroId).map((m) => (
            <label key={m.id}>
              <input type="checkbox" checked={mencoes.includes(m.id)}
                onChange={(e) => setMencoes((atual) => (e.target.checked ? [...atual, m.id] : atual.filter((x) => x !== m.id)))} />
              @{m.nome}
            </label>
          ))}
        </div>
      )}
      <div className="linha">
        {erro ? <span role="alert" className="erro">{erro}</span> : <span />}
        <button disabled={ocupado || bloqueado || !texto.trim()} onClick={() => void enviar()}>
          {modo === 'nota' ? 'Salvar nota' : 'Enviar'}
        </button>
      </div>
    </div>
  );
}

/** Número fictício novo a cada cliente simulado (mesmo número = mesmo cliente). */
function telefoneFicticio(): string {
  return `5565990${String(Math.floor(Math.random() * 1e6)).padStart(6, '0')}`;
}

/** Ensaio (canal simulado): a gestão manda mensagens de clientes fictícios, que entram na distribuição de verdade. */
export function EnsaioCliente({ empresaId, aberto = false }: { empresaId: string; aberto?: boolean }) {
  const [canais, setCanais] = useState<{ id: string; nome: string; rede: string }[]>([]);
  const [canal, setCanal] = useState<string | null>(null);
  const [telefone, setTelefone] = useState(telefoneFicticio);
  const [nome, setNome] = useState('Cliente de ensaio');
  const [texto, setTexto] = useState('');
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);

  useEffect(() => {
    let ativo = true;
    supabase.from('canais').select('id, nome, rede').eq('empresa_id', empresaId).eq('tipo', 'simulado').eq('ativo', true).order('criado_em').then(
      ({ data }) => {
        if (!ativo) return;
        const lista = (data ?? []) as { id: string; nome: string; rede: string }[];
        setCanais(lista);
        setCanal(lista[0]?.id ?? null);
      },
      () => undefined,
    );
    return () => {
      ativo = false;
    };
  }, [empresaId]);

  if (!canal) return null;
  return (
    <details className="ensaio" open={aberto}>
      <summary>Ensaio · simular mensagem de cliente</summary>
      <p className="discreto">Nada sai para o WhatsApp neste canal. Escreva <code>#falha</code> numa resposta para treinar o reenvio.</p>
      <form className="linha-form" onSubmit={(e) => {
        e.preventDefault();
        setAviso(null);
        void supabase.rpc('ensaio_mensagem_cliente', { p_canal: canal, p_telefone: telefone, p_nome: nome, p_texto: texto }).then(
          ({ data, error }) => {
            if (error) return setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
            const status = (data as { status?: StatusAtendimento }).status;
            setAviso({ tipo: 'ok', texto: `Mensagem criada · ${status ? ROTULO_ATENDIMENTO[status] : ''}` });
            setTexto('');
            setTelefone(telefoneFicticio());
          },
          () => setAviso({ tipo: 'erro', texto: 'Não foi possível simular.' }),
        );
      }}>
 {canais.length > 1 && (
          <select aria-label="Canal do cliente" value={canal ?? ""} onChange={(e) => setCanal(e.target.value)}>
            {canais.map((c) => <option key={c.id} value={c.id}>{REDES[ehRede(c.rede) ? c.rede : 'whatsapp'].nome} · {c.nome}</option>)}
          </select>
        )}
        <input aria-label="Telefone fictício" value={telefone} onChange={(e) => setTelefone(e.target.value)} className="curto" />
        <input aria-label="Nome do cliente" value={nome} onChange={(e) => setNome(e.target.value)} className="curto" />
        <input aria-label="Mensagem do cliente" placeholder="Ex.: Bom dia, tem ração de 15 kg?" value={texto} onChange={(e) => setTexto(e.target.value)} />
        <button type="submit" className="secundario" disabled={!texto.trim()}>Simular</button>
        {aviso && <span role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</span>}
      </form>
      <EnsaioMassa key={empresaId} empresaId={empresaId} canais={canais} />
    </details>
  );
}
