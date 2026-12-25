import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import { descreverExpediente, type StatusExpediente } from '../lib/escalas';
import { pushAtivo, ativarPush } from '../lib/push';
import type { Atendimento } from './Atendimento';

type ConversaResumo = { id: string; ultima_mensagem_em: string | null; ultima_origem: string | null; contatos: { nome: string | null; nome_whatsapp: string | null; telefone: string | null } | null };

const DICAS = [
  'digite / na caixa de texto para usar uma resposta rápida.',
  'cole um print com Ctrl+V para mandar como foto.',
  'arraste um PDF para a caixa de texto para enviar como documento.',
  'com a caixa de texto vazia, o microfone grava um áudio.',
  'marque "Aguardando cliente" quando a bola estiver com ele: a conversa não ocupa sua vaga.',
  'a nota interna (aba ao lado de "Mensagem ao cliente") só a equipe vê.',
];

/** Minutos desde 00:00 e dia da semana (1 = segunda) no fuso da empresa. */
export function agoraNoFuso(fuso: string, d = new Date()) {
  const partes = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: fuso, weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    .formatToParts(d).map((p) => [p.type, p.value]));
  const dia = ({ Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7 } as Record<string, number>)[partes.weekday ?? ''] ?? 0;
  return { dia, minutos: Number(partes.hour) * 60 + Number(partes.minute) };
}

export function saudacao(fuso: string, d = new Date()) {
  const { minutos } = agoraNoFuso(fuso, d);
  return minutos < 12 * 60 ? 'Bom dia' : minutos < 18 * 60 ? 'Boa tarde' : 'Boa noite';
}

export function minutosDesde(iso: string | null, agora = Date.now()) {
  return iso ? Math.max(0, Math.floor((agora - new Date(iso).getTime()) / 60000)) : 0;
}

const espera = (min: number) => (min < 1 ? 'menos de 1 min' : min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${min % 60} min`);

/** Tela da direita antes de escolher uma conversa (design aprovado em 24/12/2026). Consultor: o que fazer agora. A gestão usa o PainelGestao. */
export function PainelInicio({
  empresaId, fuso, membroId, primeiroNome, conversas, atendimentos, expediente, onAbrir, onFiltrar,
}: {
  empresaId: string;
  fuso: string;
  membroId: string | null;
  primeiroNome: string;
  conversas: ConversaResumo[];
  atendimentos: Record<string, Atendimento>;
  expediente: StatusExpediente | null;
  onAbrir: (id: string) => void;
  onFiltrar: (f: 'fila' | 'atendimento' | 'aguardando' | 'todas') => void;
}) {
  const [agora, setAgora] = useState(() => Date.now());
  const [finalizadosHoje, setFinalizadosHoje] = useState<number | null>(null);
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
      let q = supabase.from('atendimentos').select('id', { count: 'exact', head: true }).eq('empresa_id', empresaId).gte('finalizado_em', inicioDoDia).eq('status', 'finalizado');
      if (membroId) q = q.eq('responsavel_id', membroId);
      const contagem = await q;
      if (!ativo) return;
      setFinalizadosHoje(contagem.count ?? null);
    })().catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [empresaId, fuso, membroId, agora]);

  const lista = conversas.map((c) => ({ c, a: atendimentos[c.id] })).filter((x) => x.a);
  const loja = descreverExpediente(expediente, fuso);
  const dica = DICAS[Math.floor(agora / 86400000) % DICAS.length];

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
