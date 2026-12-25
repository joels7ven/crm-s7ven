import { useEffect, useMemo, useState } from 'react';
import { supabase } from '../lib/supabase';
import { descreverExpediente, type StatusExpediente } from '../lib/escalas';
import { nomeDoContato } from '../lib/caixa';
import {
  LIMITE_FILA_MIN, LIMITE_RESPOSTA_MIN, estaAtrasada, fraseDoMomento, mediaPrimeiraResposta, minutosDesde, montarAtencao, tempo, type Feedback,
} from '../lib/painel';
import { saudacao, agoraNoFuso } from './PainelInicio';
import type { Atendimento } from './Atendimento';

type ConversaResumo = { id: string; ultima_mensagem_em: string | null; ultima_origem: string | null; contatos: { nome: string | null; nome_whatsapp: string | null; telefone: string | null } | null };
type Pessoa = { id: string; nome: string };
type Presenca = { membro_id: string; online: boolean; modo: string; pausa_ate: string | null; ultimo_sinal_em: string | null };
type Intervalo = { membro_id: string; dia_semana: number; inicio: string; fim: string };
type AtendimentoHoje = { status: string; chegou_em: string; primeira_resposta_em: string | null; finalizado_em: string | null };

const paraMin = (hhmm: string) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3, 5));
const ICONE_FEEDBACK: Record<string, string> = { elogio: '💚', sugestao: '💡', reclamacao: '⚠️', critica: '⚠️' };
const ROTULO_FEEDBACK: Record<string, string> = { elogio: 'Elogio', sugestao: 'Sugestão', reclamacao: 'Reclamação', critica: 'Crítica' };

/**
 * Painel da gestão (design de 25/12/2026): a tela que o gestor deixa aberta o dia todo.
 * Ao vivo: conversas e atendimentos chegam pela Caixa; presença, alertas e números do dia por Realtime.
 */
export function PainelGestao({
  empresaId, fuso, primeiroNome, conversas, atendimentos, equipe, expediente, onAbrir, onFiltrar,
}: {
  empresaId: string;
  fuso: string;
  primeiroNome: string;
  conversas: ConversaResumo[];
  atendimentos: Record<string, Atendimento>;
  equipe: Pessoa[];
  expediente: StatusExpediente | null;
  onAbrir: (id: string) => void;
  onFiltrar: (f: 'fila' | 'atendimento' | 'aguardando' | 'todas') => void;
}) {
  const [agora, setAgora] = useState(() => Date.now());
  const [versao, setVersao] = useState(0);
  const [presencas, setPresencas] = useState<Presenca[]>([]);
  const [intervalos, setIntervalos] = useState<Intervalo[]>([]);
  const [hoje, setHoje] = useState<AtendimentoHoje[] | null>(null);
  const [feedbacks, setFeedbacks] = useState<Feedback[]>([]);

  // Relógio da tela: as esperas sobem sozinhas a cada 15 s; os números do dia recarregam a cada minuto.
  useEffect(() => {
    const id = window.setInterval(() => setAgora(Date.now()), 15000);
    const recarga = window.setInterval(() => setVersao((v) => v + 1), 60000);
    return () => {
      window.clearInterval(id);
      window.clearInterval(recarga);
    };
  }, []);

  useEffect(() => {
    const canal = supabase.channel(`painel-gestao-${empresaId}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'presencas', filter: `empresa_id=eq.${empresaId}` }, () => setVersao((v) => v + 1))
      .on('postgres_changes', { event: '*', schema: 'public', table: 'alertas', filter: `empresa_id=eq.${empresaId}` }, () => setVersao((v) => v + 1))
      .subscribe();
    return () => {
      void supabase.removeChannel(canal);
    };
  }, [empresaId]);

  useEffect(() => {
    let ativo = true;
    const inicioDoDia = new Date(Date.now() - agoraNoFuso(fuso).minutos * 60000).toISOString();
    void (async () => {
      const [pres, inter, dia, fb] = await Promise.all([
        supabase.from('presencas').select('membro_id, online, modo, pausa_ate, ultimo_sinal_em').eq('empresa_id', empresaId),
        supabase.from('escala_intervalos').select('membro_id, dia_semana, inicio, fim'),
        supabase.from('atendimentos').select('status, chegou_em, primeira_resposta_em, finalizado_em').eq('empresa_id', empresaId).gte('chegou_em', inicioDoDia).limit(1000),
        supabase.from('alertas').select('id, criado_em, lido_em, detalhes').eq('empresa_id', empresaId).eq('tipo', 'feedback_cliente')
          .or(`lido_em.is.null,criado_em.gte.${inicioDoDia}`).order('criado_em', { ascending: false }).limit(50),
      ]);
      if (!ativo) return;
      setPresencas((pres.data ?? []) as Presenca[]);
      setIntervalos((inter.data ?? []) as Intervalo[]);
      if (!dia.error) setHoje((dia.data ?? []) as AtendimentoHoje[]);
      if (!fb.error) setFeedbacks((fb.data ?? []) as Feedback[]);
    })().catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [empresaId, fuso, versao]);

  const lista = useMemo(() => conversas.map((c) => ({ c, a: atendimentos[c.id] })).filter((x): x is { c: ConversaResumo; a: Atendimento } => !!x.a), [conversas, atendimentos]);
  const nomeVendedor = (id: string | null) => equipe.find((p) => p.id === id)?.nome ?? 'o vendedor';
  const nomeConversa = (id: string | null | undefined) => nomeDoContato(conversas.find((c) => c.id === id)?.contatos ?? null);

  const { dia, minutos } = agoraNoFuso(fuso, new Date(agora));
  const hora = (iso: string) => new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(new Date(iso));
  const vendedores = equipe.map((p) => {
    const pr = presencas.find((x) => x.membro_id === p.id);
    const conversasDele = lista.filter((x) => x.a.responsavel_id === p.id && x.a.status !== 'finalizado').length;
    const online = !!pr?.online && !!pr.ultimo_sinal_em && agora - new Date(pr.ultimo_sinal_em).getTime() < 90000;
    const almoco = intervalos.find((i) => i.membro_id === p.id && i.dia_semana === dia && minutos >= paraMin(i.inicio) && minutos < paraMin(i.fim));
    const pausa = pr?.pausa_ate && new Date(pr.pausa_ate).getTime() > agora;
    const estado = !online ? 'offline' : almoco ? 'almoco' : pausa ? 'pausa' : pr?.modo === 'externo' ? 'externo' : 'disponivel';
    const texto = { offline: 'Offline', almoco: `Almoço até ${almoco?.fim.slice(0, 5)}`, pausa: `Pausa até ${pr?.pausa_ate ? hora(pr.pausa_ate) : ''}`, externo: 'Em atendimento externo', disponivel: 'Disponível' }[estado];
    return { ...p, estado, texto, conversasDele };
  }).filter((v) => presencas.some((x) => x.membro_id === v.id) || v.conversasDele > 0)
    .sort((p, q) => (p.estado === 'offline' ? 1 : 0) - (q.estado === 'offline' ? 1 : 0) || p.nome.localeCompare(q.nome));

  const fila = lista.filter((x) => x.a.status === 'fila' || x.a.status === 'fora_expediente');
  const emAtendimento = lista.filter((x) => x.a.status === 'em_atendimento').length;
  const aguardando = lista.filter((x) => x.a.status === 'aguardando_cliente').length;
  const atrasadas = lista.filter((x) => estaAtrasada(x.a, agora));
  const atencao = montarAtencao({
    agora, lista, feedbacks, nomeConversa, nomeVendedor,
    lojaAberta: !!expediente?.aberta, alguemDisponivel: vendedores.some((v) => v.estado === 'disponivel'),
  });
  const faixa = fraseDoMomento(primeiroNome, atencao);
  const esperas = [
    ...lista.filter((x) => x.a.status === 'fila').map((x) => minutosDesde(x.a.chegou_em, agora)),
    ...lista.filter((x) => x.a.status === 'em_atendimento' && x.c.ultima_origem === 'cliente').map((x) => minutosDesde(x.c.ultima_mensagem_em, agora)),
  ];
  const maiorEspera = esperas.length ? Math.max(...esperas) : null;
  const chegaram = hoje?.length ?? null;
  const finalizados = hoje ? hoje.filter((a) => a.finalizado_em).length : null;
  const primeira = hoje ? mediaPrimeiraResposta(hoje) : null;
  const vozDoCliente = feedbacks.slice(0, 6);
  const loja = descreverExpediente(expediente, fuso);
  const urgentes = atencao.filter((i) => i.nivel === 'perigo').length;

  // Aba do navegador avisa mesmo com outra aba na frente.
  useEffect(() => {
    const anterior = document.title;
    document.title = urgentes > 0 ? `(${urgentes}) Atenção · Chat Closer` : 'Painel · Chat Closer';
    return () => {
      document.title = anterior;
    };
  }, [urgentes]);

  const marcarVisto = (id: number) => {
    setFeedbacks((atual) => atual.map((f) => (f.id === id ? { ...f, lido_em: new Date().toISOString() } : f)));
    void supabase.rpc('marcar_alerta_lido', { p_alerta: id }).then(() => setVersao((v) => v + 1), () => setVersao((v) => v + 1));
  };

  return (
    <div className="painel-inicio painel-gestao">
      <header className="inicio-topo">
        <div>
          <h2 className="inicio-titulo">{saudacao(fuso)}{primeiroNome ? `, ${primeiroNome}` : ''}</h2>
          <p className="discreto"><span className="ao-vivo" aria-hidden="true" /> Ao vivo · como está a loja agora</p>
        </div>
        {loja && <span className={`inicio-loja ${expediente?.aberta ? '' : 'fechada'}`}>{loja}</span>}
      </header>

      <section className={`painel-faixa ${faixa.nivel}`} role={faixa.nivel === 'perigo' ? 'alert' : 'status'} aria-live="polite">
        <strong>{faixa.texto}</strong>
        {atencao.length > 0 && (
          <ul className="painel-atencao">
            {atencao.slice(0, 6).map((i) => (
              <li key={i.chave} className={`inicio-alerta-item ${i.nivel}`}>
                <span><strong>{i.titulo}</strong> · {i.texto}{!i.texto.includes(' há ') && <span className="discreto"> · há {tempo(i.minutos)}</span>}</span>
                <span className="painel-acoes">
                  {i.conversaId && <button className="link" onClick={() => onAbrir(i.conversaId as string)}>{i.acao}</button>}
                  {i.alertaId && <button className="link" onClick={() => marcarVisto(i.alertaId as number)}>Marcar como visto</button>}
                </span>
              </li>
            ))}
            {atencao.length > 6 && <li className="discreto">E mais {atencao.length - 6}.</li>}
          </ul>
        )}
      </section>

      <div className="inicio-quatro">
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('fila')}><strong className="cor-info">{fila.length}</strong><span>na fila</span></button>
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('atendimento')}><strong>{emAtendimento}</strong><span>em atendimento</span></button>
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('aguardando')}><strong>{aguardando}</strong><span>aguardando cliente</span></button>
        <button className={`inicio-cartao inicio-contador ${atrasadas.length ? 'perigo' : ''}`} onClick={() => atrasadas[0] && onAbrir(atrasadas[0].c.id)}
          disabled={!atrasadas.length}><strong>{atrasadas.length}</strong><span>{atrasadas.length === 1 ? 'atrasada' : 'atrasadas'}</span></button>
      </div>

      <section className="inicio-cartao">
        <h3 className="rotulo-secao">Hoje</h3>
        <div className="inicio-numeros painel-hoje">
          <div><strong>{chegaram ?? '—'}</strong><span>clientes chegaram</span></div>
          <div><strong>{finalizados ?? '—'}</strong><span>atendimentos finalizados</span></div>
          <div><strong>{primeira === null ? '—' : tempo(primeira)}</strong><span>até a 1ª resposta (média)</span></div>
          <div className={maiorEspera !== null && maiorEspera >= LIMITE_RESPOSTA_MIN ? 'cor-critico' : ''}>
            <strong>{maiorEspera === null ? '—' : tempo(maiorEspera)}</strong><span>maior espera agora</span>
          </div>
        </div>
      </section>

      <div className="inicio-grade">
        <section className="inicio-cartao">
          <h3 className="rotulo-secao">Quem está trabalhando</h3>
          {vendedores.length === 0 && <p className="discreto">Ninguém abriu o app hoje ainda.</p>}
          <ul className="inicio-equipe">
            {vendedores.map((v) => (
              <li key={v.id}>
                <span><span className={`bolinha ${v.estado}`} aria-hidden="true" /> {v.nome}</span>
                <span className="discreto">{v.texto}{v.conversasDele ? ` · ${v.conversasDele} ${v.conversasDele === 1 ? 'conversa' : 'conversas'}` : ''}</span>
              </li>
            ))}
          </ul>
        </section>
        <section className="inicio-cartao">
          <h3 className="rotulo-secao">O que os clientes disseram</h3>
          {vozDoCliente.length === 0 && <p className="discreto">Nenhum elogio, sugestão ou reclamação hoje. Quando a IA registrar um, ele aparece aqui na hora.</p>}
          <ul className="painel-voz">
            {vozDoCliente.map((f) => {
              const tipo = f.detalhes?.tipo ?? '';
              return (
                <li key={f.id} className={`voz-${tipo}`}>
                  <span className="voz-icone" aria-hidden="true">{ICONE_FEEDBACK[tipo] ?? '💬'}</span>
                  <span>
                    <span><strong>{ROTULO_FEEDBACK[tipo] ?? 'Comentário'}</strong> · {nomeConversa(f.detalhes?.conversa_id)} · <span className="discreto">{hora(f.criado_em)}</span></span>
                    <span className="voz-texto">“{(f.detalhes?.texto ?? '').trim().slice(0, 200)}”</span>
                    {f.detalhes?.conversa_id && <button className="link" onClick={() => onAbrir(f.detalhes.conversa_id as string)}>Abrir a conversa</button>}
                  </span>
                </li>
              );
            })}
          </ul>
        </section>
      </div>
      <p className="inicio-dica">Entram nos alertas: fila acima de {LIMITE_FILA_MIN} min, cliente sem resposta acima de {LIMITE_RESPOSTA_MIN} min, prazo estourado, loja aberta sem ninguém disponível e reclamações.</p>
    </div>
  );
}
