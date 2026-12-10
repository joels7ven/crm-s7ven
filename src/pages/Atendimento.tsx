import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import {
  ROTULO_ATENDIMENTO, ROTULO_PRESENCA, estadoPresenca, textoPrazo,
  type EstadoPresenca, type StatusAtendimento,
} from '../lib/escalas';
import { mensagemDeErro } from '../lib/texto';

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
    <div className="presenca" aria-label="Minha disponibilidade">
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

/** Situação do atendimento na conversa aberta + transferir e encerrar (versão conferida no banco, R-24). */
export function PainelAtendimento({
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
  const [agora, setAgora] = useState(() => new Date());

  useEffect(() => {
    const id = window.setInterval(() => setAgora(new Date()), 15000);
    return () => window.clearInterval(id);
  }, []);

  if (!atendimento) return <p className="faixa-atendimento discreto">Sem atendimento aberto nesta conversa.</p>;

  const responsavel = vendedores.find((v) => v.id === atendimento.responsavel_id)?.nome;
  const meu = atendimento.responsavel_id !== null && atendimento.responsavel_id === membroId;
  const podeAgir = souGestao || meu;
  const prazo = atendimento.status === 'em_atendimento' && !atendimento.resposta_atribuicao_em ? textoPrazo(atendimento.prazo_resposta_em, agora) : null;

  async function agir(rpc: 'transferir_atendimento' | 'finalizar_atendimento', ok: string) {
    if (!atendimento) return;
    setOcupado(true);
    setAviso(null);
    try {
      const args = rpc === 'transferir_atendimento'
        ? { p_atendimento: atendimento.id, p_versao: atendimento.versao, p_para: destino || null }
        : { p_atendimento: atendimento.id, p_versao: atendimento.versao };
      const { error } = await supabase.rpc(rpc, args);
      setAviso(error ? { tipo: 'erro', texto: mensagemDeErro(error) } : { tipo: 'ok', texto: ok });
      if (!error) setDestino('');
    } catch {
      setAviso({ tipo: 'erro', texto: 'Não foi possível concluir. Tente de novo.' });
    } finally {
      setOcupado(false);
      onMudou();
    }
  }

  return (
    <div className="faixa-atendimento">
      <span className={`etiqueta status-${atendimento.status}`}>{ROTULO_ATENDIMENTO[atendimento.status]}</span>
      {responsavel && <span>com <strong>{meu ? 'você' : responsavel}</strong></span>}
      {prazo && <span className={prazo.atrasado ? 'erro' : 'discreto'}>{prazo.texto}</span>}
      {atendimento.prioridade > 0 && <span className="etiqueta prioridade">prioridade {atendimento.prioridade}</span>}
      {podeAgir && atendimento.status !== 'finalizado' && (
        <span className="acoes">
          <select value={destino} onChange={(e) => setDestino(e.target.value)} aria-label="Transferir para">
            <option value="">Próximo disponível</option>
            {vendedores.filter((v) => v.id !== atendimento.responsavel_id).map((v) => <option key={v.id} value={v.id}>{v.nome}</option>)}
          </select>
          <button className="secundario" disabled={ocupado} onClick={() => void agir('transferir_atendimento', 'Atendimento transferido.')}>Transferir</button>
          {atendimento.responsavel_id && (
            <button className="secundario" disabled={ocupado} onClick={() => void agir('finalizar_atendimento', 'Atendimento encerrado.')}>Encerrar</button>
          )}
        </span>
      )}
      {aviso && <span role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</span>}
    </div>
  );
}

type Alerta = { id: number; atendimento_id: string | null; membro_id: string | null; criado_em: string };

/** Alertas de atraso para a gestão (R-25). */
export function AlertasGestao({ empresaId, vendedores, fuso }: { empresaId: string; vendedores: { id: string; nome: string }[]; fuso: string }) {
  const [alertas, setAlertas] = useState<Alerta[]>([]);
  const [versao, setVersao] = useState(0);

  useEffect(() => {
    let ativo = true;
    supabase.from('alertas').select('id, atendimento_id, membro_id, criado_em').eq('empresa_id', empresaId).is('lido_em', null)
      .order('criado_em', { ascending: false }).limit(50).then(
        ({ data }) => {
          if (ativo) setAlertas((data ?? []) as Alerta[]);
        },
        () => undefined,
      );
    const canal = supabase.channel(`alertas-${empresaId}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'alertas', filter: `empresa_id=eq.${empresaId}` }, () => setVersao((v) => v + 1))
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
      <summary>⚠ {alertas.length === 1 ? '1 atraso de primeira resposta' : `${alertas.length} atrasos de primeira resposta`}</summary>
      <ul>
        {alertas.map((a) => (
          <li key={a.id} className="linha">
            <span>{hora(a.criado_em)} · {vendedores.find((v) => v.id === a.membro_id)?.nome ?? 'Vendedor'} passou do prazo</span>
            <button className="link" onClick={() => void supabase.rpc('marcar_alerta_lido', { p_alerta: a.id }).then(() => setVersao((v) => v + 1), () => undefined)}>
              Marcar como visto
            </button>
          </li>
        ))}
      </ul>
    </details>
  );
}
