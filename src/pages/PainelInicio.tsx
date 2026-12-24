import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import { descreverExpediente, type StatusExpediente } from '../lib/escalas';
import { nomeDoContato } from '../lib/caixa';
import { pushAtivo, ativarPush } from '../lib/push';
import type { Atendimento } from './Atendimento';

type ConversaResumo = { id: string; ultima_mensagem_em: string | null; ultima_origem: string | null; contatos: { nome: string | null; nome_whatsapp: string | null; telefone: string | null } | null };
type Pessoa = { id: string; nome: string };
type Presenca = { membro_id: string; online: boolean; modo: string; pausa_ate: string | null; ultimo_sinal_em: string | null };
type Intervalo = { membro_id: string; dia_semana: number; inicio: string; fim: string };

const DICAS = [
  'digite / na caixa de texto para usar uma resposta rápida.',
  'cole um print com Ctrl+V para mandar como foto.',
  'arraste um PDF para a caixa de texto para enviar como documento.',
  'com a caixa de texto vazia, o microfone grava um áudio.',
  'marque "Aguardando cliente" quando a bola estiver com ele: a conversa não ocupa sua vaga.',
  'a nota interna (aba ao lado de "Mensagem ao cliente") só a equipe vê.',
];

/** Minutos desde 00:00 e dia da semana (1 = segunda) no fuso da empresa. */
function agoraNoFuso(fuso: string, d = new Date()) {
  const partes = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: fuso, weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    .formatToParts(d).map((p) => [p.type, p.value]));
  const dia = ({ Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7 } as Record<string, number>)[partes.weekday ?? ''] ?? 0;
  return { dia, minutos: Number(partes.hour) * 60 + Number(partes.minute) };
}
const paraMin = (hhmm: string) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3, 5));

export function saudacao(fuso: string, d = new Date()) {
  const { minutos } = agoraNoFuso(fuso, d);
  return minutos < 12 * 60 ? 'Bom dia' : minutos < 18 * 60 ? 'Boa tarde' : 'Boa noite';
}

export function minutosDesde(iso: string | null, agora = Date.now()) {
  return iso ? Math.max(0, Math.floor((agora - new Date(iso).getTime()) / 60000)) : 0;
}

const espera = (min: number) => (min < 1 ? 'menos de 1 min' : min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${min % 60} min`);

/** Tela da direita antes de escolher uma conversa (design aprovado em 24/12/2026). Consultor: o que fazer agora. Gestão: como está a loja. */
export function PainelInicio({
  empresaId, fuso, souGestao, membroId, primeiroNome, conversas, atendimentos, equipe, expediente, onAbrir, onFiltrar,
}: {
  empresaId: string;
  fuso: string;
  souGestao: boolean;
  membroId: string | null;
  primeiroNome: string;
  conversas: ConversaResumo[];
  atendimentos: Record<string, Atendimento>;
  equipe: Pessoa[];
  expediente: StatusExpediente | null;
  onAbrir: (id: string) => void;
  onFiltrar: (f: 'fila' | 'atendimento' | 'aguardando' | 'todas') => void;
}) {
  const [agora, setAgora] = useState(() => Date.now());
  const [finalizadosHoje, setFinalizadosHoje] = useState<number | null>(null);
  const [presencas, setPresencas] = useState<Presenca[]>([]);
  const [intervalos, setIntervalos] = useState<Intervalo[]>([]);
  const [push, setPush] = useState(pushAtivo);
  const [ativando, setAtivando] = useState(false);

  useEffect(() => {
    const id = window.setInterval(() => setAgora(Date.now()), 30000);
    return () => window.clearInterval(id);
  }, []);

  useEffect(() => {
    let ativo = true;
    const inicioDoDia = new Date(Date.now() - agoraNoFuso(fuso).minutos * 60000).toISOString();
    void (async () => {
      let q = supabase.from('atendimentos').select('id', { count: 'exact', head: true }).eq('empresa_id', empresaId).gte(souGestao ? 'chegou_em' : 'finalizado_em', inicioDoDia);
      if (!souGestao && membroId) q = q.eq('responsavel_id', membroId).eq('status', 'finalizado');
      const [contagem, pres, inter] = await Promise.all([
        q,
        souGestao ? supabase.from('presencas').select('membro_id, online, modo, pausa_ate, ultimo_sinal_em').eq('empresa_id', empresaId) : Promise.resolve({ data: [] }),
        souGestao ? supabase.from('escala_intervalos').select('membro_id, dia_semana, inicio, fim') : Promise.resolve({ data: [] }),
      ]);
      if (!ativo) return;
      setFinalizadosHoje(contagem.count ?? null);
      setPresencas((pres.data ?? []) as Presenca[]);
      setIntervalos((inter.data ?? []) as Intervalo[]);
    })().catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [empresaId, fuso, souGestao, membroId, agora]);

  const lista = conversas.map((c) => ({ c, a: atendimentos[c.id] })).filter((x) => x.a);
  const atrasada = (a: Atendimento) => a.status === 'em_atendimento' && !a.resposta_atribuicao_em && !!a.prazo_resposta_em && new Date(a.prazo_resposta_em).getTime() < agora;
  const loja = descreverExpediente(expediente, fuso);
  const dica = DICAS[Math.floor(agora / 86400000) % DICAS.length];

  if (!souGestao) {
    const minhas = lista.filter((x) => x.a?.responsavel_id === membroId);
    const esperando = minhas.filter((x) => x.a?.status === 'em_atendimento' && x.c.ultima_origem === 'cliente')
      .sort((p, q) => (p.c.ultima_mensagem_em ?? '').localeCompare(q.c.ultima_mensagem_em ?? ''));
    const maisAntiga = esperando[0];
    const aguardando = minhas.filter((x) => x.a?.status === 'aguardando_cliente').length;
    const emAtendimento = minhas.filter((x) => x.a?.status === 'em_atendimento').length;
    return (
      <div className="painel-inicio">
        <header>
          <h2 className="inicio-titulo">{saudacao(fuso)}{primeiroNome ? `, ${primeiroNome}` : ''}</h2>
          {loja && <p className="discreto">Loja: {loja.toLowerCase()}</p>}
        </header>
        <section className="inicio-destaque">
          <div>
            <strong className="inicio-numero">{esperando.length}</strong>
            <span className="inicio-rotulo">{esperando.length === 1 ? 'cliente esperando sua resposta' : 'clientes esperando sua resposta'}</span>
            {maisAntiga
              ? <span className="inicio-alerta">O mais antigo está esperando há {espera(minutosDesde(maisAntiga.c.ultima_mensagem_em, agora))}</span>
              : <span className="discreto">Tudo respondido por aqui.</span>}
          </div>
          {maisAntiga && <button className="inicio-botao" onClick={() => onAbrir(maisAntiga.c.id)}>Abrir o mais antigo →</button>}
        </section>
        <div className="inicio-grade">
          <section className="inicio-cartao">
            <h3 className="rotulo-secao">Meu dia</h3>
            <div className="inicio-numeros">
              <button className="link" onClick={() => onFiltrar('atendimento')}><strong>{emAtendimento}</strong><span>em atendimento</span></button>
              <button className="link" onClick={() => onFiltrar('aguardando')}><strong>{aguardando}</strong><span>aguardando cliente</span></button>
              <div><strong>{finalizadosHoje ?? '—'}</strong><span>finalizados hoje</span></div>
            </div>
          </section>
          {!push && (
            <section className="inicio-cartao inicio-aviso">
              <strong>Ative os avisos neste aparelho</strong>
              <span>Assim você recebe cliente novo mesmo com o app fechado.</span>
              <button disabled={ativando} onClick={() => {
                setAtivando(true);
                void ativarPush(empresaId).then(() => setPush(true), () => undefined).finally(() => setAtivando(false));
              }}>Ativar avisos</button>
            </section>
          )}
        </div>
        <p className="inicio-dica"><strong>Dica do dia:</strong> {dica}</p>
      </div>
    );
  }

  const fila = lista.filter((x) => x.a?.status === 'fila' || x.a?.status === 'fora_expediente');
  const emAtendimento = lista.filter((x) => x.a?.status === 'em_atendimento').length;
  const aguardando = lista.filter((x) => x.a?.status === 'aguardando_cliente').length;
  const atrasadas = lista.filter((x) => x.a && atrasada(x.a));
  const { dia, minutos } = agoraNoFuso(fuso, new Date(agora));
  const vendedores = equipe.map((p) => {
    const pr = presencas.find((x) => x.membro_id === p.id);
    const conversasDele = lista.filter((x) => x.a?.responsavel_id === p.id && x.a?.status !== 'finalizado').length;
    const online = !!pr?.online && !!pr.ultimo_sinal_em && agora - new Date(pr.ultimo_sinal_em).getTime() < 90000;
    const almoco = intervalos.find((i) => i.membro_id === p.id && i.dia_semana === dia && minutos >= paraMin(i.inicio) && minutos < paraMin(i.fim));
    const pausa = pr?.pausa_ate && new Date(pr.pausa_ate).getTime() > agora;
    const hora = (iso: string) => new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, hour: '2-digit', minute: '2-digit' }).format(new Date(iso));
    const estado = !online ? 'offline' : almoco ? 'almoco' : pausa ? 'pausa' : pr?.modo === 'externo' ? 'externo' : 'disponivel';
    const texto = { offline: 'Offline', almoco: `Almoço até ${almoco?.fim.slice(0, 5)}`, pausa: `Pausa até ${pr?.pausa_ate ? hora(pr.pausa_ate) : ''}`, externo: 'Em atendimento externo', disponivel: 'Disponível' }[estado];
    return { ...p, estado, texto, conversasDele };
  }).filter((v) => presencas.some((x) => x.membro_id === v.id) || v.conversasDele > 0)
    .sort((p, q) => (p.estado === 'offline' ? 1 : 0) - (q.estado === 'offline' ? 1 : 0) || p.nome.localeCompare(q.nome));

  return (
    <div className="painel-inicio">
      <header className="inicio-topo">
        <div>
          <h2 className="inicio-titulo">{saudacao(fuso)}{primeiroNome ? `, ${primeiroNome}` : ''}</h2>
          <p className="discreto">Como está a loja agora · atualiza sozinho</p>
        </div>
        {loja && <span className={`inicio-loja ${expediente?.aberta ? '' : 'fechada'}`}>{loja}</span>}
      </header>
      <div className="inicio-quatro">
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('fila')}><strong className="cor-info">{fila.length}</strong><span>na fila</span></button>
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('atendimento')}><strong>{emAtendimento}</strong><span>em atendimento</span></button>
        <button className="inicio-cartao inicio-contador" onClick={() => onFiltrar('aguardando')}><strong>{aguardando}</strong><span>aguardando cliente</span></button>
        <button className={`inicio-cartao inicio-contador ${atrasadas.length ? 'perigo' : ''}`} onClick={() => atrasadas[0] && onAbrir(atrasadas[0].c.id)}
          disabled={!atrasadas.length}><strong>{atrasadas.length}</strong><span>{atrasadas.length === 1 ? 'atrasada' : 'atrasadas'}</span></button>
      </div>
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
          <h3 className="rotulo-secao">Precisa de atenção</h3>
          {atrasadas.length === 0 && fila.length === 0 && <p className="discreto">Nada atrasado e ninguém esperando na fila. 👍</p>}
          {atrasadas.slice(0, 3).map((x) => (
            <div key={x.c.id} className="inicio-alerta-item perigo">
              <strong>Prazo estourado</strong> · {nomeDoContato(x.c.contatos)} espera {equipe.find((p) => p.id === x.a?.responsavel_id)?.nome ?? 'o vendedor'} há {espera(minutosDesde(x.c.ultima_mensagem_em, agora))}
              <button className="link" onClick={() => onAbrir(x.c.id)}>Abrir para transferir</button>
            </div>
          ))}
          {fila.slice(0, 3).map((x) => (
            <div key={x.c.id} className="inicio-alerta-item">
              <strong>Na fila</strong> · {nomeDoContato(x.c.contatos)} esperando há {espera(minutosDesde(x.a?.chegou_em ?? null, agora))}
              <button className="link" onClick={() => onAbrir(x.c.id)}>Abrir a conversa</button>
            </div>
          ))}
          {finalizadosHoje !== null && <p className="discreto">Hoje: {finalizadosHoje} {finalizadosHoje === 1 ? 'atendimento chegou' : 'atendimentos chegaram'} à Caixa.</p>}
        </section>
      </div>
    </div>
  );
}
