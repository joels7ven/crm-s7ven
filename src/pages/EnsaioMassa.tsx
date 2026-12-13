import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';

type Resumo = { total: number; chegaram: number; cancelados: number; falhas: number; reenvios: number;
  na_fila: number; espera_media: number; espera_maxima: number; atrasos: number; falhas_envio: number;
  reenvios_respostas: number; vendedores: { nome: string; quantidade: number }[] };

export function EnsaioMassa({ empresaId, canais }: { empresaId: string; canais: { id: string; nome: string; rede: string }[] }) {
  const [quantidade, setQuantidade] = useState(20);
  const [minutos, setMinutos] = useState(0);
  const [selecionados, setSelecionados] = useState<string[]>([]);
  const [lote, setLote] = useState<string | null>(null);
  const [resumo, setResumo] = useState<Resumo | null>(null);
  const [ocupado, setOcupado] = useState(false);
  const [aviso, setAviso] = useState('');
  const [erro, setErro] = useState('');
  // Mantém a mesma chave ao repetir após uma falha de conexão.
  const [chave, setChave] = useState(() => crypto.randomUUID());
  useEffect(() => {
    let ativo = true;
    void supabase.from('ensaio_lotes').select('id').eq('empresa_id', empresaId).order('criado_em', { ascending: false }).limit(1).maybeSingle()
      .then(({ data }) => { if (ativo && data) setLote(data.id as string); }, () => undefined);
    return () => { ativo = false; };
  }, [empresaId]);
  useEffect(() => {
    if (!lote) return;
    let ativo = true;
    const carregar = async () => {
      try {
        const { data, error } = await supabase.rpc('ensaio_resumo', { p_lote: lote });
        if (!ativo) return;
        if (error) setErro('Não foi possível atualizar o resumo. Tentaremos novamente.');
        else { setResumo(data as Resumo); setErro(''); }
      } catch { if (ativo) setErro('Sem conexão para atualizar o resumo.'); }
    };
    void carregar();
    const timer = window.setInterval(() => void carregar(), 5000);
    return () => { ativo = false; clearInterval(timer); };
  }, [lote]);

  async function iniciar() {
    setOcupado(true); setErro(''); setAviso('');
    try {
      const { data, error } = await supabase.rpc('ensaio_iniciar', { p_empresa: empresaId, p_chave: chave,
        p_quantidade: quantidade, p_minutos: minutos, p_canais: selecionados });
      if (error) throw new Error(error.message);
      setLote(data as string); setChave(crypto.randomUUID());
      setAviso('Ensaio agendado. Os clientes chegam em até um minuto do horário previsto, mesmo com a aba fechada.');
    } catch (e) { setErro(e instanceof Error ? e.message : 'Não foi possível agendar o ensaio.'); }
    finally { setOcupado(false); }
  }
  async function limpar() {
    if (!window.confirm('Encerrar todos os atendimentos desta empresa de ensaio e cancelar os clientes ainda agendados?')) return;
    setOcupado(true); setErro(''); setAviso('');
    try {
      const { data, error } = await supabase.rpc('ensaio_limpar', { p_empresa: empresaId });
      if (error) throw new Error(error.message);
      setAviso(`${data as number} atendimentos encerrados. Os clientes ainda agendados foram cancelados.`);
    } catch (e) { setErro(e instanceof Error ? e.message : 'Não foi possível limpar o ensaio.'); }
    finally { setOcupado(false); }
  }
  return <section className="ensaio-massa" aria-label="Teste em massa">
    <h3>Teste em massa</h3>
    <p className="discreto">Clientes fictícios com mensagens variadas de agropecuária e pet. Use uma empresa sem canais reais.</p>
    <form onSubmit={(e) => { e.preventDefault(); void iniciar(); }}>
      <div className="linha-form">
        <label>Quantidade <input type="number" min={1} max={50} required value={quantidade} onChange={(e) => setQuantidade(e.target.valueAsNumber)} /></label>
        <label>Em quantos minutos <input type="number" min={0} max={120} required value={minutos} onChange={(e) => setMinutos(e.target.valueAsNumber)} /></label>
        <span className="discreto">0 = todos de uma vez</span>
      </div>
      <fieldset><legend>Canais simulados</legend>
        {canais.filter((c) => ['whatsapp','instagram'].includes(c.rede)).map((c) => <label key={c.id}>
          <input type="checkbox" checked={selecionados.includes(c.id)} onChange={(e) => setSelecionados((atual) => e.target.checked ? [...atual,c.id] : atual.filter((id) => id !== c.id))} /> {c.nome}
        </label>)}
      </fieldset>
      <div className="linha-form">
        <button disabled={ocupado || selecionados.length === 0}>Iniciar teste em massa</button>
        <button type="button" className="secundario" disabled={ocupado} onClick={() => void limpar()}>Limpar ensaio</button>
      </div>
    </form>
    {aviso && <p role="status">{aviso}</p>}
    {erro && <p role="alert" className="erro">{erro}</p>}
    {resumo && <div aria-live="polite">
      <h4>{resumo.chegaram + resumo.cancelados + resumo.falhas >= resumo.total ? 'Resumo do ensaio' : 'Ensaio em andamento'}</h4>
      <p>{resumo.chegaram} de {resumo.total} clientes chegaram · {resumo.na_fila} na fila · {resumo.cancelados} cancelados</p>
      <p>Espera na fila: média de {resumo.espera_media} s · máxima de {resumo.espera_maxima} s. Inclui quem ainda espera.</p>
      <p>{resumo.atrasos} alertas de atraso · {resumo.falhas} falhas na chegada · {resumo.reenvios} novas tentativas de chegada</p>
      <p>{resumo.falhas_envio} respostas com falha · {resumo.reenvios_respostas} reenvios de respostas</p>
      <ul>{resumo.vendedores.map((v, i) => <li key={i}>{v.nome}: {v.quantidade} clientes</li>)}</ul>
    </div>}
  </section>;
}
