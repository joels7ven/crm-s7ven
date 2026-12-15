import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import {
  DIAS_SEMANA, FERIADOS_NACIONAIS, descreverExpediente, descreverFeriado, paraEscala, paraExpediente, semana, validarSemana,
  type LinhaDia, type StatusExpediente,
} from '../lib/escalas';
import { mensagemDeErro } from '../lib/texto';
import { ROTULO_TEMA, TEMAS, definirTemaDaEmpresa } from '../lib/tema';
import { Moldura } from './Moldura';

type Feriado = { id: string; nome: string; mes: number | null; dia: number | null; pascoa_offset: number | null };
type Excecao = { data: string; tipo: 'fechado' | 'aberto_especial'; abre: string | null; fecha: string | null; motivo: string | null };
type Config = { fuso: string; nome: string; tema: string; assinar_mensagens: boolean; nome_atendimento_ia: string | null; capacidade_padrao: number; prazo_resposta_seg: number; carteira_ativa: boolean; permitir_puxar_fila: boolean };
type Vendedor = { id: string; usuario_id: string; capacidade: number | null; nome: string };
type Folga = { id: string; membro_id: string; tipo: 'folga' | 'ferias' | 'cobertura'; data_inicio: string; data_fim: string; motivo: string | null };
type Aviso = { tipo: 'ok' | 'erro'; texto: string } | null;

const ROTULO_FOLGA = { folga: 'Folga', ferias: 'Férias', cobertura: 'Cobertura' } as const;

/** Expediente da loja, feriados, distribuição e escalas dos vendedores (admin). As regras valem no banco (R-28). */
export function Escalas() {
  const { empresaId = '' } = useParams();
  const [config, setConfig] = useState<Config | null>(null);
  const [status, setStatus] = useState<StatusExpediente | null>(null);
  const [loja, setLoja] = useState<LinhaDia[]>(semana());
  const [feriados, setFeriados] = useState<Feriado[]>([]);
  const [excecoes, setExcecoes] = useState<Excecao[]>([]);
  const [vendedores, setVendedores] = useState<Vendedor[]>([]);
  const [escalas, setEscalas] = useState<Record<string, LinhaDia[]>>({});
  const [temEscala, setTemEscala] = useState<Record<string, boolean>>({});
  const [folgas, setFolgas] = useState<Folga[]>([]);
  const [aviso, setAviso] = useState<Aviso>(null);
  const [versao, setVersao] = useState(0);
  const recarregar = () => setVersao((v) => v + 1);

  useEffect(() => {
    let ativo = true;
    async function buscar() {
      try {
        const [emp, exp, fer, exc, mem, esc, inter, fol, st] = await Promise.all([
          supabase.from('empresas').select('nome, fuso, tema, assinar_mensagens, nome_atendimento_ia, capacidade_padrao, prazo_resposta_seg, carteira_ativa, permitir_puxar_fila').eq('id', empresaId).maybeSingle(),
          supabase.from('calendario_expediente').select('dia_semana, abre, fecha').eq('empresa_id', empresaId),
          supabase.from('calendario_feriados').select('id, nome, mes, dia, pascoa_offset').eq('empresa_id', empresaId).order('mes', { nullsFirst: false }).order('dia'),
          supabase.from('calendario_excecoes').select('data, tipo, abre, fecha, motivo').eq('empresa_id', empresaId).order('data'),
          supabase.from('membros').select('id, usuario_id, capacidade').eq('empresa_id', empresaId).eq('papel', 'vendedor').eq('ativo', true).order('criado_em'),
          supabase.from('escalas').select('membro_id, dia_semana, entrada, saida').eq('empresa_id', empresaId),
          supabase.from('escala_intervalos').select('membro_id, dia_semana, inicio, fim').eq('empresa_id', empresaId),
          supabase.from('escala_excecoes').select('id, membro_id, tipo, data_inicio, data_fim, motivo').eq('empresa_id', empresaId).order('data_inicio'),
          supabase.rpc('expediente_agora', { p_empresa: empresaId }),
        ]);
        if (!ativo) return;
        if (emp.error || !emp.data) return setAviso({ tipo: 'erro', texto: 'Não foi possível carregar a empresa.' });
        setConfig(emp.data as Config);
        definirTemaDaEmpresa((emp.data as Config).tema);
        setStatus((st.data as StatusExpediente | null) ?? null);
        setLoja(semana(exp.data ?? []));
        setFeriados((fer.data ?? []) as Feriado[]);
        setExcecoes((exc.data ?? []) as Excecao[]);
        setFolgas((fol.data ?? []) as Folga[]);
        const ids = (mem.data ?? []).map((m) => m.usuario_id as string);
        const perfis = ids.length ? await supabase.from('perfis').select('id, nome, email').in('id', ids) : { data: [] };
        if (!ativo) return;
        const porId = new Map((perfis.data ?? []).map((p) => [p.id as string, (p.nome as string | null) || (p.email as string | null) || 'Vendedor']));
        const lista = (mem.data ?? []).map((m) => ({ id: m.id as string, usuario_id: m.usuario_id as string, capacidade: m.capacidade as number | null, nome: porId.get(m.usuario_id as string) ?? 'Vendedor' }));
        setVendedores(lista);
        const porMembro: Record<string, LinhaDia[]> = {};
        const tem: Record<string, boolean> = {};
        for (const v of lista) {
          const linhas = (esc.data ?? []).filter((e) => e.membro_id === v.id).map((e) => ({ dia_semana: e.dia_semana as number, abre: e.entrada as string, fecha: e.saida as string }));
          tem[v.id] = linhas.length > 0;
          porMembro[v.id] = semana(linhas, (inter.data ?? []).filter((i) => i.membro_id === v.id) as { dia_semana: number; inicio: string; fim: string }[]);
        }
        setEscalas(porMembro);
        setTemEscala(tem);
      } catch {
        if (ativo) setAviso({ tipo: 'erro', texto: 'Não foi possível carregar as escalas.' });
      }
    }
    void buscar();
    return () => {
      ativo = false;
    };
  }, [empresaId, versao]);

  async function executar(promessa: PromiseLike<{ error: unknown }>, ok: string) {
    setAviso(null);
    try {
      const { error } = await promessa;
      setAviso(error ? { tipo: 'erro', texto: mensagemDeErro(error) } : { tipo: 'ok', texto: ok });
    } catch {
      setAviso({ tipo: 'erro', texto: 'Não foi possível concluir. Tente de novo.' });
    }
    recarregar();
  }

  function salvarLoja() {
    const erro = validarSemana(loja);
    if (erro) return setAviso({ tipo: 'erro', texto: erro });
    void executar(supabase.rpc('salvar_expediente', { p_empresa: empresaId, p_dias: paraExpediente(loja) }), 'Expediente salvo.');
  }

  function salvarEscala(v: Vendedor, seguirLoja: boolean) {
    const linhas = escalas[v.id] ?? semana();
    if (!seguirLoja) {
      const erro = validarSemana(linhas);
      if (erro) return setAviso({ tipo: 'erro', texto: `${v.nome}: ${erro}` });
    }
    void executar(
      supabase.rpc('salvar_escala', { p_membro: v.id, p_dias: seguirLoja ? [] : paraEscala(linhas) }),
      seguirLoja ? `${v.nome} segue o expediente da loja.` : `Escala de ${v.nome} salva.`,
    );
  }

  async function adicionarNacionais() {
    const existentes = new Set(feriados.map((f) => f.nome.toLowerCase()));
    const novos = FERIADOS_NACIONAIS.filter((f) => !existentes.has(f.nome.toLowerCase()));
    setAviso(null);
    for (const f of novos) {
      const { error } = await supabase.rpc('salvar_feriado', {
        p_empresa: empresaId, p_nome: f.nome, p_mes: f.mes ?? null, p_dia: f.dia ?? null, p_pascoa_offset: f.pascoa_offset ?? null,
      });
      if (error) {
        setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
        return recarregar();
      }
    }
    setAviso({ tipo: 'ok', texto: novos.length ? `${novos.length} feriados nacionais adicionados.` : 'Os feriados nacionais já estavam na lista.' });
    recarregar();
  }

  if (!config) {
    return (
      <Moldura empresaId={empresaId} area="loja">
        <main className="pagina">
          {aviso ? <p role="alert" className="erro">{aviso.texto}</p> : <p>Carregando…</p>}
        </main>
      </Moldura>
    );
  }

  return (
    <Moldura empresaId={empresaId} area="loja">
    <main className="pagina">
      <h1>Configurações da loja <span className="discreto">· {config.nome}</span></h1>
      {status && <p className={`etiqueta-status ${status.aberta ? 'aberta' : 'fechada'}`}>{descreverExpediente(status, config.fuso)}</p>}
      {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}

      <section className="bloco">
        <h2>Como a equipe aparece para o cliente</h2>
        <AssinaturaLoja config={config} onSalvar={(assinar, nomeIa) => void executar(supabase.rpc('configurar_assinatura', {
          p_empresa: empresaId, p_assinar: assinar, p_nome_ia: nomeIa,
        }), 'Salvo.')} />
      </section>

      <section className="bloco">
        <h2>Tema da empresa</h2>
        <p className="discreto">Vale para toda a equipe. Cada pessoa ainda pode escolher o próprio tema no topo da tela.</p>
        <div className="temas">
          {TEMAS.map((t) => (
            <button key={t} type="button" data-tema={t} className={`amostra-tema ${config.tema === t ? 'ativo' : ''}`} aria-pressed={config.tema === t}
              onClick={() => void executar(supabase.rpc('definir_tema_empresa', { p_empresa: empresaId, p_tema: t }), `Tema ${ROTULO_TEMA[t]} aplicado.`)}>
              <span className="amostra-cores"><i /><i /><i /></span>
              <strong>{ROTULO_TEMA[t]}</strong>
            </button>
          ))}
        </div>
      </section>

      <section className="bloco">
        <h2>Expediente da loja</h2>
        <p className="discreto">Horário de atendimento no fuso {config.fuso}. Dia desmarcado = loja fechada.</p>
        <SemanaEditor linhas={loja} onChange={setLoja} />
        <div><button onClick={salvarLoja}>Salvar expediente</button></div>
      </section>

      <section className="bloco">
        <h2>Feriados</h2>
        <ul className="lista">
          {feriados.map((f) => (
            <li key={f.id} className="linha">
              <strong>{f.nome}</strong>
              <span className="discreto">{descreverFeriado(f)}</span>
              <button className="link" onClick={() => void executar(supabase.rpc('remover_feriado', { p_feriado: f.id }), 'Feriado removido.')}>Remover</button>
            </li>
          ))}
          {feriados.length === 0 && <li className="discreto">Nenhum feriado cadastrado.</li>}
        </ul>
        <NovoFeriado onSalvar={(nome, mes, dia) => void executar(
          supabase.rpc('salvar_feriado', { p_empresa: empresaId, p_nome: nome, p_mes: mes, p_dia: dia, p_pascoa_offset: null }), 'Feriado adicionado.')} />
        <div><button className="secundario" onClick={() => void adicionarNacionais()}>Adicionar feriados nacionais</button></div>
      </section>

      <section className="bloco">
        <h2>Datas especiais</h2>
        <p className="discreto">Fechar a loja num dia comum ou abrir num horário diferente (ex.: inventário, véspera de Natal).</p>
        <ul className="lista">
          {excecoes.map((x) => (
            <li key={x.data} className="linha">
              <strong>{x.data.split('-').reverse().join('/')}</strong>
              <span>{x.tipo === 'fechado' ? 'Fechada' : `Aberta ${x.abre?.slice(0, 5)}–${x.fecha?.slice(0, 5)}`}</span>
              {x.motivo && <span className="discreto">{x.motivo}</span>}
              <button className="link" onClick={() => void executar(
                supabase.rpc('salvar_excecao_calendario', { p_empresa: empresaId, p_data: x.data, p_tipo: null }), 'Data especial removida.')}>Remover</button>
            </li>
          ))}
        </ul>
        <NovaDataEspecial onSalvar={(data, tipo, abre, fecha, motivo) => void executar(
          supabase.rpc('salvar_excecao_calendario', { p_empresa: empresaId, p_data: data, p_tipo: tipo, p_abre: abre, p_fecha: fecha, p_motivo: motivo }),
          'Data especial salva.')} />
      </section>

      <section className="bloco">
        <h2>Distribuição</h2>
        <ConfigDistribuicao key={JSON.stringify(config)} config={config} onSalvar={(c) => void executar(supabase.rpc('configurar_distribuicao', {
          p_empresa: empresaId, p_capacidade_padrao: c.capacidade_padrao, p_prazo_resposta_seg: c.prazo_resposta_seg,
          p_carteira_ativa: c.carteira_ativa, p_permitir_puxar_fila: c.permitir_puxar_fila,
        }), 'Distribuição salva.')} />
      </section>

      <section className="bloco">
        <h2>Vendedores</h2>
        {vendedores.length === 0 && <p className="discreto">Nenhum vendedor ativo. Convide pela tela Equipe.</p>}
        {vendedores.map((v) => (
          <details key={v.id} className="cartao-largo">
            <summary>{v.nome} <span className="discreto">· {temEscala[v.id] ? 'escala própria' : 'segue a loja'} · capacidade {v.capacidade ?? `${config.capacidade_padrao} (padrão)`}</span></summary>
            <div className="bloco">
              <label className="linha">
                Capacidade (conversas ao mesmo tempo)
                <input type="number" min={1} max={50} defaultValue={v.capacidade ?? ''} placeholder={String(config.capacidade_padrao)} className="curto"
                  onBlur={(e) => {
                    const n = e.target.value ? Number(e.target.value) : null;
                    if (n === v.capacidade) return;
                    void executar(supabase.rpc('definir_capacidade_membro', { p_membro: v.id, p_capacidade: n }), 'Capacidade salva.');
                  }} />
              </label>
              <SemanaEditor linhas={escalas[v.id] ?? semana()} comIntervalo
                onChange={(l) => setEscalas((atual) => ({ ...atual, [v.id]: l }))} />
              <div className="acoes">
                <button onClick={() => salvarEscala(v, false)}>Salvar escala</button>
                {temEscala[v.id] && <button className="secundario" onClick={() => salvarEscala(v, true)}>Seguir o expediente da loja</button>}
              </div>
              <h3>Folgas, férias e coberturas</h3>
              <ul className="lista">
                {folgas.filter((f) => f.membro_id === v.id).map((f) => (
                  <li key={f.id} className="linha">
                    <strong>{ROTULO_FOLGA[f.tipo]}</strong>
                    <span>{f.data_inicio.split('-').reverse().join('/')}{f.data_fim !== f.data_inicio && ` a ${f.data_fim.split('-').reverse().join('/')}`}</span>
                    {f.motivo && <span className="discreto">{f.motivo}</span>}
                    <button className="link" onClick={() => void executar(supabase.rpc('remover_excecao_escala', { p_excecao: f.id }), 'Removido.')}>Remover</button>
                  </li>
                ))}
              </ul>
              <NovaFolga onSalvar={(tipo, inicio, fim, entrada, saida, motivo) => void executar(supabase.rpc('salvar_excecao_escala', {
                p_membro: v.id, p_tipo: tipo, p_inicio: inicio, p_fim: fim, p_entrada: entrada, p_saida: saida, p_motivo: motivo,
              }), 'Salvo.')} />
            </div>
          </details>
        ))}
      </section>
    </main>
    </Moldura>
  );
}

function AssinaturaLoja({ config, onSalvar }: { config: Config; onSalvar: (assinar: boolean, nomeIa: string | null) => void }) {
  const [assinar, setAssinar] = useState(config.assinar_mensagens);
  const [nomeIa, setNomeIa] = useState(config.nome_atendimento_ia ?? '');
  return (
    <form className="grade-form" onSubmit={(e) => { e.preventDefault(); onSalvar(assinar, nomeIa.trim() || null); }}>
      <label className="linha">
        <input type="checkbox" checked={assinar} onChange={(e) => setAssinar(e.target.checked)} />
        Mostrar o nome de quem atende no topo da mensagem (ex.: <strong>*Jozélio Ciríaco:*</strong>)
      </label>
      <label>
        Nome da IA na Caixa
        <input value={nomeIa} onChange={(e) => setNomeIa(e.target.value)} placeholder="Atendimento EP" maxLength={40} />
      </label>
      <p className="discreto">O nome de cada vendedor é ajustado em Equipe (ou por ele mesmo, no menu do perfil).</p>
      <button type="submit" className="secundario">Salvar</button>
    </form>
  );
}

function SemanaEditor({ linhas, onChange, comIntervalo }: { linhas: LinhaDia[]; onChange: (l: LinhaDia[]) => void; comIntervalo?: boolean }) {
  const mudar = (dia: number, parte: Partial<LinhaDia>) => onChange(linhas.map((l) => (l.dia === dia ? { ...l, ...parte } : l)));
  return (
    <table className="tabela-semana">
      <thead>
        <tr><th>Dia</th><th>Início</th><th>Fim</th>{comIntervalo && <th>Almoço / intervalo</th>}</tr>
      </thead>
      <tbody>
        {linhas.map((l) => {
          const nome = DIAS_SEMANA.find((d) => d.dia === l.dia)?.nome ?? '';
          const intervalo = l.intervalos[0];
          return (
            <tr key={l.dia} className={l.ativo ? undefined : 'inativo'}>
              <td><label className="linha"><input type="checkbox" checked={l.ativo} onChange={(e) => mudar(l.dia, { ativo: e.target.checked })} /> {nome}</label></td>
              <td><input type="time" aria-label={`${nome} início`} value={l.abre} disabled={!l.ativo} onChange={(e) => mudar(l.dia, { abre: e.target.value })} /></td>
              <td><input type="time" aria-label={`${nome} fim`} value={l.fecha} disabled={!l.ativo} onChange={(e) => mudar(l.dia, { fecha: e.target.value })} /></td>
              {comIntervalo && (
                <td className="linha">
                  <input type="time" aria-label={`${nome} início do intervalo`} value={intervalo?.inicio ?? ''} disabled={!l.ativo}
                    onChange={(e) => mudar(l.dia, { intervalos: e.target.value ? [{ inicio: e.target.value, fim: intervalo?.fim ?? '' }] : [] })} />
                  <input type="time" aria-label={`${nome} fim do intervalo`} value={intervalo?.fim ?? ''} disabled={!l.ativo || !intervalo}
                    onChange={(e) => mudar(l.dia, { intervalos: [{ inicio: intervalo?.inicio ?? '', fim: e.target.value }] })} />
                </td>
              )}
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}

function NovoFeriado({ onSalvar }: { onSalvar: (nome: string, mes: number, dia: number) => void }) {
  const [nome, setNome] = useState('');
  const [data, setData] = useState('');
  return (
    <form className="linha-form" onSubmit={(e) => {
      e.preventDefault();
      const m = /^(\d{2})\/(\d{2})$/.exec(data.trim());
      if (!nome.trim() || !m) return;
      onSalvar(nome.trim(), Number(m[2]), Number(m[1]));
      setNome('');
      setData('');
    }}>
      <input placeholder="Nome (ex.: Aniversário da cidade)" value={nome} onChange={(e) => setNome(e.target.value)} aria-label="Nome do feriado" />
      <input placeholder="dd/mm" value={data} onChange={(e) => setData(e.target.value)} aria-label="Dia e mês" className="curto" />
      <button type="submit" className="secundario">Adicionar</button>
    </form>
  );
}

function NovaDataEspecial({ onSalvar }: { onSalvar: (data: string, tipo: 'fechado' | 'aberto_especial', abre: string | null, fecha: string | null, motivo: string) => void }) {
  const [data, setData] = useState('');
  const [tipo, setTipo] = useState<'fechado' | 'aberto_especial'>('fechado');
  const [abre, setAbre] = useState('08:00');
  const [fecha, setFecha] = useState('12:00');
  const [motivo, setMotivo] = useState('');
  return (
    <form className="linha-form" onSubmit={(e) => {
      e.preventDefault();
      if (!data) return;
      onSalvar(data, tipo, tipo === 'fechado' ? null : abre, tipo === 'fechado' ? null : fecha, motivo);
      setMotivo('');
    }}>
      <input type="date" value={data} onChange={(e) => setData(e.target.value)} aria-label="Data" className="curto" />
      <select value={tipo} onChange={(e) => setTipo(e.target.value as 'fechado' | 'aberto_especial')} aria-label="Tipo">
        <option value="fechado">Fechada</option>
        <option value="aberto_especial">Horário especial</option>
      </select>
      {tipo === 'aberto_especial' && (
        <>
          <input type="time" value={abre} onChange={(e) => setAbre(e.target.value)} aria-label="Abre" className="curto" />
          <input type="time" value={fecha} onChange={(e) => setFecha(e.target.value)} aria-label="Fecha" className="curto" />
        </>
      )}
      <input placeholder="Motivo (opcional)" value={motivo} onChange={(e) => setMotivo(e.target.value)} aria-label="Motivo" />
      <button type="submit" className="secundario">Salvar data</button>
    </form>
  );
}

function ConfigDistribuicao({ config, onSalvar }: { config: Config; onSalvar: (c: Config) => void }) {
  const [c, setC] = useState(config);
  return (
    <form className="grade-form" onSubmit={(e) => {
      e.preventDefault();
      onSalvar(c);
    }}>
      <label>Capacidade padrão por vendedor
        <input type="number" min={1} max={50} value={c.capacidade_padrao} onChange={(e) => setC({ ...c, capacidade_padrao: Number(e.target.value) })} />
      </label>
      <label>Prazo da primeira resposta (minutos)
        <input type="number" min={1} max={120} value={Math.round(c.prazo_resposta_seg / 60)} onChange={(e) => setC({ ...c, prazo_resposta_seg: Number(e.target.value) * 60 })} />
      </label>
      <label className="linha"><input type="checkbox" checked={c.carteira_ativa} onChange={(e) => setC({ ...c, carteira_ativa: e.target.checked })} /> Cliente da carteira vai primeiro para o dono</label>
      <label className="linha"><input type="checkbox" checked={c.permitir_puxar_fila} onChange={(e) => setC({ ...c, permitir_puxar_fila: e.target.checked })} /> Vendedor pode puxar conversa da fila</label>
      <div><button type="submit">Salvar distribuição</button></div>
    </form>
  );
}

function NovaFolga({ onSalvar }: {
  onSalvar: (tipo: 'folga' | 'ferias' | 'cobertura', inicio: string, fim: string, entrada: string | null, saida: string | null, motivo: string) => void;
}) {
  const [tipo, setTipo] = useState<'folga' | 'ferias' | 'cobertura'>('folga');
  const [inicio, setInicio] = useState('');
  const [fim, setFim] = useState('');
  const [entrada, setEntrada] = useState('07:00');
  const [saida, setSaida] = useState('12:00');
  const [motivo, setMotivo] = useState('');
  return (
    <form className="linha-form" onSubmit={(e) => {
      e.preventDefault();
      if (!inicio) return;
      onSalvar(tipo, inicio, fim || inicio, tipo === 'cobertura' ? entrada : null, tipo === 'cobertura' ? saida : null, motivo);
      setMotivo('');
    }}>
      <select value={tipo} onChange={(e) => setTipo(e.target.value as 'folga' | 'ferias' | 'cobertura')} aria-label="Tipo">
        <option value="folga">Folga</option>
        <option value="ferias">Férias</option>
        <option value="cobertura">Cobertura (dia extra)</option>
      </select>
      <input type="date" value={inicio} onChange={(e) => setInicio(e.target.value)} aria-label="De" className="curto" />
      <input type="date" value={fim} onChange={(e) => setFim(e.target.value)} aria-label="Até" className="curto" />
      {tipo === 'cobertura' && (
        <>
          <input type="time" value={entrada} onChange={(e) => setEntrada(e.target.value)} aria-label="Entrada" className="curto" />
          <input type="time" value={saida} onChange={(e) => setSaida(e.target.value)} aria-label="Saída" className="curto" />
        </>
      )}
      <input placeholder="Motivo (opcional)" value={motivo} onChange={(e) => setMotivo(e.target.value)} aria-label="Motivo" />
      <button type="submit" className="secundario">Adicionar</button>
    </form>
  );
}
