import { useEffect, useMemo, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { formatarMomento, formatarTelefone, nomeDoContato, previaAssinatura, rotuloAutor, tirarAssinatura, type Origem, type RespostaRapida } from '../lib/caixa';
import { ROTULO_ATENDIMENTO, descreverExpediente, type StatusExpediente } from '../lib/escalas';
import {
  AcoesAtendimento, AlertasGestao, CAMPOS_ATENDIMENTO, CAMPOS_ENVIO, CAMPOS_NOTA, Compositor, LinhaAtendimento, PresencaVendedor, ROTULO_ENVIO, editarEnvio, reenviar,
  type Atendimento, type Envio, type Nota,
} from './Atendimento';
import { definirTemaDaEmpresa } from '../lib/tema';
import { IconeRede } from './IconeRede';
import { AvisosNaTela } from './AvisosNaTela';
import { CartaoResumo } from './CartaoResumo';
import { avisar, iniciais, previaCurta } from '../lib/notificacoes';
import { Moldura } from './Moldura';
import { PainelContato } from './PainelContato';
import { PainelInicio } from './PainelInicio';
import { PainelGestao } from './PainelGestao';

type Contato = { nome: string | null; nome_whatsapp: string | null; telefone: string | null };
type Conversa = {
  id: string;
  ultima_mensagem_em: string | null;
  ultima_previa: string | null;
  ultima_origem: Origem | null;
  total_mensagens: number;
  rede: string;
  contatos: Contato | null;
};
type Mensagem = {
  id: string;
  conversa_id: string;
  direcao: 'entrada' | 'saida';
  origem: Origem;
  tipo: string;
  texto: string | null;
  midia_status: string;
  midia_path: string | null;
  midia_mime: string | null;
  midia_nome: string | null;
  midia_erro: string | null;
  apagada_em: string | null;
  enviada_em: string;
  autor_membro_id: string | null;
};

const CAMPOS_CONVERSA = 'id, ultima_mensagem_em, ultima_previa, ultima_origem, total_mensagens, rede, contatos(nome, nome_whatsapp, telefone)';
const CAMPOS_MENSAGEM = 'id, conversa_id, direcao, origem, tipo, texto, midia_status, midia_path, midia_mime, midia_nome, midia_erro, apagada_em, enviada_em, autor_membro_id';

type Filtro = 'todas' | 'minhas' | 'fila' | 'atendimento' | 'aguardando';

/** Caixa (P1 espelho + P2 distribuição). Admin/gestor veem tudo; o vendedor vê as conversas dele (o banco decide, R-04, R-42). */
export function Caixa() {
  const { empresaId = '' } = useParams();
  const [eu, setEu] = useState<{ id: string; papel: string } | null>(null);
  const [vendedores, setVendedores] = useState<{ id: string; nome: string }[]>([]);
  const [equipe, setEquipe] = useState<{ id: string; nome: string }[]>([]);
  const [envios, setEnvios] = useState<Envio[]>([]);
  const [notas, setNotas] = useState<Nota[]>([]);
  const [recargaConversa, setRecargaConversa] = useState(0);
  const [versaoRascunho, setVersaoRascunho] = useState(0);
  const [atendimentos, setAtendimentos] = useState<Record<string, Atendimento>>({});
  const [expediente, setExpediente] = useState<StatusExpediente | null>(null);
  const [filtro, setFiltro] = useState<Filtro>('todas');
  const filtroDefinido = useRef(false);
  // Últimos valores para os avisos em tempo real (os ouvintes do Supabase são criados uma vez).
  const refEu = useRef<{ id: string; papel: string } | null>(null);
  const refAtendimentos = useRef<Record<string, Atendimento>>({});
  const refConversas = useRef<Conversa[]>([]);
  const refAberta = useRef<string | null>(null);
  const refAbrir = useRef<(id: string) => void>(() => undefined);
  const [recarga, setRecarga] = useState(0);
  const [fuso, setFuso] = useState('America/Cuiaba');
  const [nomeEmpresa, setNomeEmpresa] = useState('');
  const [conversas, setConversas] = useState<Conversa[]>([]);
  const [aberta, setAberta] = useState<string | null>(() => new URLSearchParams(window.location.search).get('conversa'));
  const [mensagens, setMensagens] = useState<Mensagem[]>([]);
  const [busca, setBusca] = useState('');
  const [nomeIa, setNomeIa] = useState<string | null>(null);
  const [assinar, setAssinar] = useState(true);
  const [meuNome, setMeuNome] = useState('');
  const [respostas, setRespostas] = useState<RespostaRapida[]>([]);
  const [almoco, setAlmoco] = useState('');
  const [verContato, setVerContato] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const [carregando, setCarregando] = useState(true);
  const fim = useRef<HTMLDivElement | null>(null);

  // Empresa + conversas + tempo real das conversas.
  useEffect(() => {
    let ativo = true;
    async function carregar() {
      try {
        const { data: usuario } = await supabase.auth.getUser();
        const [empresa, lista, membros, abertos, exp] = await Promise.all([
          supabase.from('empresas').select('nome, fuso, tema, assinar_mensagens, nome_atendimento_ia').eq('id', empresaId).maybeSingle(),
          supabase.from('conversas').select(CAMPOS_CONVERSA).eq('empresa_id', empresaId)
            .order('ultima_mensagem_em', { ascending: false, nullsFirst: false }).limit(200),
          supabase.from('membros').select('id, usuario_id, papel, nome_exibicao').eq('empresa_id', empresaId).eq('ativo', true),
          supabase.from('atendimentos').select(CAMPOS_ATENDIMENTO).eq('empresa_id', empresaId).neq('status', 'finalizado').limit(500),
          supabase.rpc('expediente_agora', { p_empresa: empresaId }),
        ]);
        if (!ativo) return;
        const lista_membros = membros.data ?? [];
        const meu = lista_membros.find((m) => m.usuario_id === usuario.user?.id);
        setEu(meu ? { id: meu.id as string, papel: meu.papel as string } : null);
        if (!filtroDefinido.current) {
          filtroDefinido.current = true;
          if (meu?.papel === 'vendedor') setFiltro('minhas');
        }
        const doVendedor = lista_membros.filter((m) => m.papel === 'vendedor');
        const perfis = lista_membros.length
          ? await supabase.from('perfis').select('id, nome, email').in('id', lista_membros.map((m) => m.usuario_id as string))
          : { data: [] };
        if (!ativo) return;
        const nomes = new Map((perfis.data ?? []).map((p) => [p.id as string, (p.nome as string | null) || (p.email as string | null) || 'Vendedor']));
        const nomeDe = (m: { usuario_id: unknown; nome_exibicao?: unknown }, padrao: string) =>
          ((m.nome_exibicao as string | null) ?? '').trim() || nomes.get(m.usuario_id as string) || padrao;
        setVendedores(doVendedor.map((m) => ({ id: m.id as string, nome: nomeDe(m, 'Vendedor') })));
        setEquipe(lista_membros.filter((m) => m.papel !== 'financeiro').map((m) => ({ id: m.id as string, nome: nomeDe(m, 'Equipe') })));
        if (meu) {
          const perfilMeu = (perfis.data ?? []).find((x) => x.id === meu.usuario_id);
          setMeuNome(((meu.nome_exibicao as string | null) ?? '').trim() || ((perfilMeu?.nome as string | null) ?? '').trim());
        }
        const [rapidas, intervalos] = await Promise.all([
          supabase.from('respostas_rapidas').select('id, atalho, texto').eq('empresa_id', empresaId).order('atalho'),
          meu?.papel === 'vendedor'
            ? supabase.from('escala_intervalos').select('dia_semana, inicio, fim').eq('membro_id', meu.id)
            : Promise.resolve({ data: [] as { dia_semana: number; inicio: string; fim: string }[] }),
        ]);
        if (!ativo) return;
        setRespostas((rapidas.data ?? []) as RespostaRapida[]);
        const diaHoje = Number(new Intl.DateTimeFormat('en-US', { timeZone: (empresa.data?.fuso as string | undefined) ?? 'America/Cuiaba', weekday: 'short' })
          .formatToParts(new Date()).map((x) => ({ Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7 } as Record<string, number>)[x.value]).find(Boolean) ?? 0);
        const hoje = ((intervalos.data ?? []) as { dia_semana: number; inicio: string; fim: string }[]).filter((i) => i.dia_semana === diaHoje);
        setAlmoco(hoje.map((i) => `${i.inicio.slice(0, 5)}–${i.fim.slice(0, 5)}`).join(', '));
        setAtendimentos(Object.fromEntries(((abertos.data ?? []) as Atendimento[]).map((a) => [a.conversa_id, a])));
        setExpediente((exp.data as StatusExpediente | null) ?? null);
        if (empresa.data) {
          setFuso(empresa.data.fuso as string);
          setNomeEmpresa(empresa.data.nome as string);
          definirTemaDaEmpresa(empresa.data.tema as string);
          setAssinar((empresa.data.assinar_mensagens as boolean | null) ?? true);
          setNomeIa((empresa.data.nome_atendimento_ia as string | null) ?? null);
        }
        if (lista.error) setErro('Não foi possível carregar as conversas.');
        else setConversas((lista.data ?? []) as unknown as Conversa[]);
      } catch {
        if (ativo) setErro('Não foi possível carregar as conversas.');
      } finally {
        if (ativo) setCarregando(false);
      }
    }
    void carregar();

    let conectouAntes = false;
    const canal = supabase
      .channel(`caixa-conversas-${empresaId}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'conversas', filter: `empresa_id=eq.${empresaId}` }, (mudanca) => {
        const id = (mudanca.new as { id?: string }).id;
        if (!id) return;
        void supabase.from('conversas').select(CAMPOS_CONVERSA).eq('id', id).maybeSingle().then(
          ({ data }) => {
            if (!ativo || !data) return;
            const nova = data as unknown as Conversa;
            const antes = refConversas.current.find((c) => c.id === nova.id);
            const mensagemNova = nova.ultima_origem === 'cliente' && nova.ultima_mensagem_em !== antes?.ultima_mensagem_em;
            if (mensagemNova) {
              const a = refAtendimentos.current[nova.id];
              const euAgora = refEu.current;
              const minha = Boolean(euAgora && a?.responsavel_id === euAgora.id);
              const esperando = a?.status === 'fila' || a?.status === 'fora_expediente';
              const gestao = euAgora?.papel === 'admin' || euAgora?.papel === 'gestor';
              const jaAberta = refAberta.current === nova.id && !document.hidden && document.hasFocus();
              if ((minha || (gestao && esperando)) && !jaAberta) {
                const nome = nomeDoContato(nova.contatos);
                avisar(
                  { id: `msg-${nova.id}-${nova.ultima_mensagem_em ?? ''}`, tipo: 'mensagem', titulo: nome, nome,
                    texto: previaCurta(nova.ultima_previa), rede: nova.rede, conversaId: nova.id },
                  () => refAbrir.current(nova.id),
                );
              }
            }
            setConversas((atual) =>
              [nova, ...atual.filter((c) => c.id !== nova.id)].sort((a, b) =>
                (b.ultima_mensagem_em ?? '').localeCompare(a.ultima_mensagem_em ?? '')),
            );
          },
          () => undefined,
        );
      })
      .on('postgres_changes', { event: '*', schema: 'public', table: 'atendimentos', filter: `empresa_id=eq.${empresaId}` }, (mudanca) => {
        const a = mudanca.new as Atendimento;
        if (!a?.conversa_id) return;
        const antes = refAtendimentos.current[a.conversa_id];
        const euAgora = refEu.current;
        // O vendedor só passa a enxergar a conversa quando ela é atribuída a ele: o aviso de
        // "conversa nova" não chega antes. Busca agora para ela entrar na lista sem atualizar a página.
        if (a.status !== 'finalizado' && !refConversas.current.some((x) => x.id === a.conversa_id)) {
          void supabase.from('conversas').select(CAMPOS_CONVERSA).eq('id', a.conversa_id).maybeSingle().then(
            ({ data }) => {
              if (!ativo || !data) return;
              const nova = data as unknown as Conversa;
              setConversas((atual) =>
                [nova, ...atual.filter((c) => c.id !== nova.id)].sort((x, y) =>
                  (y.ultima_mensagem_em ?? '').localeCompare(x.ultima_mensagem_em ?? '')),
              );
            },
            () => undefined,
          );
        }
        if (euAgora && a.responsavel_id === euAgora.id && a.status === 'em_atendimento' && antes?.responsavel_id !== euAgora.id) {
          const c = refConversas.current.find((x) => x.id === a.conversa_id);
          const nome = nomeDoContato(c?.contatos ?? null);
          avisar(
            { id: `atr-${a.id}-${a.versao}`, tipo: 'nova_conversa', titulo: `Nova conversa: ${nome}`, nome,
              texto: c?.ultima_previa ? previaCurta(c.ultima_previa) : 'Um cliente foi encaminhado para você.', rede: c?.rede, conversaId: a.conversa_id },
            () => refAbrir.current(a.conversa_id),
          );
        }
        setAtendimentos((atual) => {
          const copia = { ...atual };
          if (a.status === 'finalizado') delete copia[a.conversa_id];
          else copia[a.conversa_id] = a;
          return copia;
        });
      })
      .subscribe((estado) => {
        // Se a conexão caiu e voltou (celular dormiu, internet oscilou), recarrega o que pode ter passado.
        if (estado !== 'SUBSCRIBED') return;
        if (conectouAntes) void carregar();
        conectouAntes = true;
      });
    const aoVoltar = () => { if (document.visibilityState === 'visible') void carregar(); };
    document.addEventListener('visibilitychange', aoVoltar);
    return () => {
      ativo = false;
      document.removeEventListener('visibilitychange', aoVoltar);
      void supabase.removeChannel(canal);
    };
  }, [empresaId, recarga]);

  // Mensagens da conversa aberta + tempo real.
  useEffect(() => {
    if (!aberta) return;
    let ativo = true;
    supabase.from('mensagens').select(CAMPOS_MENSAGEM).eq('conversa_id', aberta).order('enviada_em').limit(500).then(
      ({ data, error }) => {
        if (!ativo) return;
        if (error) setErro('Não foi possível carregar as mensagens.');
        else setMensagens((data ?? []) as Mensagem[]);
      },
      () => {
        if (ativo) setErro('Não foi possível carregar as mensagens.');
      },
    );
    Promise.all([
      supabase.from('envios').select(CAMPOS_ENVIO).eq('conversa_id', aberta).not('status', 'in', '(enviado,descartado)').order('criado_em'),
      supabase.from('notas_internas').select(CAMPOS_NOTA).eq('conversa_id', aberta).order('criado_em').limit(200),
    ]).then(
      ([e, n]) => {
        if (!ativo) return;
        setEnvios((e.data ?? []) as Envio[]);
        setNotas((n.data ?? []) as Nota[]);
      },
      () => undefined,
    );
    const canal = supabase
      .channel(`caixa-mensagens-${aberta}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'envios', filter: `conversa_id=eq.${aberta}` }, (mudanca) => {
        const novo = mudanca.new as Envio;
        if (!novo?.id) return;
        setEnvios((atual) => [...atual.filter((x) => x.id !== novo.id), ...(novo.status === 'enviado' || novo.status === 'descartado' ? [] : [novo])]
          .sort((a, b) => a.criado_em.localeCompare(b.criado_em)));
      })
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'notas_internas', filter: `conversa_id=eq.${aberta}` }, (mudanca) => {
        const nova = mudanca.new as Nota;
        if (nova?.id) setNotas((atual) => [...atual.filter((x) => x.id !== nova.id), nova]);
      })
      .on('postgres_changes', { event: '*', schema: 'public', table: 'mensagens', filter: `conversa_id=eq.${aberta}` }, (mudanca) => {
        const nova = mudanca.new as Mensagem;
        if (!nova?.id) return;
        setMensagens((atual) =>
          [...atual.filter((m) => m.id !== nova.id), nova].sort((a, b) => a.enviada_em.localeCompare(b.enviada_em)));
      })
      .subscribe();
    return () => {
      ativo = false;
      void supabase.removeChannel(canal);
    };
  }, [aberta, recargaConversa]);

  useEffect(() => {
    fim.current?.scrollIntoView({ block: 'end' });
  }, [mensagens.length, notas.length, envios.length]);

  const souGestao = eu?.papel === 'admin' || eu?.papel === 'gestor';

  const filtradas = useMemo(() => {
    const termo = busca.trim().toLowerCase();
    const porFiltro = conversas.filter((c) => {
      const a = atendimentos[c.id];
      if (filtro === 'minhas') return a?.responsavel_id === eu?.id && a?.status === 'em_atendimento';
      if (filtro === 'aguardando') return a?.status === 'aguardando_cliente' && (souGestao || a?.responsavel_id === eu?.id);
      if (filtro === 'fila') return a?.status === 'fila' || a?.status === 'fora_expediente';
      if (filtro === 'atendimento') return a?.status === 'em_atendimento';
      return true;
    });
    if (!termo) return porFiltro;
    const digitos = termo.replace(/\D/g, '');
    return porFiltro.filter((c) =>
      nomeDoContato(c.contatos).toLowerCase().includes(termo) ||
      (digitos.length >= 3 && (c.contatos?.telefone ?? '').includes(digitos)));
  }, [busca, conversas, atendimentos, filtro, eu?.id, souGestao]);

  const conversaAberta = conversas.find((c) => c.id === aberta) ?? null;

  // Mensagens e notas internas na mesma linha do tempo, por horário.
  const linhaDoTempo = useMemo(() => [
    ...mensagens.map((m) => ({ tipo: 'mensagem' as const, quando: m.enviada_em, m })),
    ...notas.map((n) => ({ tipo: 'nota' as const, quando: n.criado_em, n })),
  ].sort((a, b) => new Date(a.quando).getTime() - new Date(b.quando).getTime()), [mensagens, notas]);

  function abrir(id: string | null) {
    if (id === aberta) return;
    setMensagens([]);
    setEnvios([]);
    setNotas([]);
    setAberta(id);
  }

  // Mantém os valores atuais à mão para os avisos em tempo real.
  useEffect(() => {
    refEu.current = eu;
    refAtendimentos.current = atendimentos;
    refConversas.current = conversas;
    refAberta.current = aberta;
    refAbrir.current = (id: string) => {
      setFiltro('todas');
      abrir(id);
    };
  });

  const contar = (f: Filtro) => conversas.filter((c) => {
    const at = atendimentos[c.id];
    if (f === 'minhas') return at?.responsavel_id === eu?.id && at?.status === 'em_atendimento';
    if (f === 'aguardando') return at?.status === 'aguardando_cliente' && (souGestao || at?.responsavel_id === eu?.id);
    if (f === 'fila') return at?.status === 'fila' || at?.status === 'fora_expediente';
    if (f === 'atendimento') return at?.status === 'em_atendimento';
    return true;
  }).length;
  const filtrosVisiveis: Filtro[] = souGestao ? ['todas', 'fila', 'atendimento', 'aguardando'] : ['minhas', 'aguardando', 'todas'];
  const ROTULO_FILTRO: Record<Filtro, string> = { todas: 'Todas', minhas: 'Minhas', fila: 'Na fila', atendimento: 'Em atendimento', aguardando: 'Aguardando cliente' };
  const esperando = souGestao ? contar('fila') : conversas.filter((c) => atendimentos[c.id]?.responsavel_id === eu?.id
    && atendimentos[c.id]?.status === 'em_atendimento' && c.ultima_origem === 'cliente').length;
  const atendimentoAberto = conversaAberta ? atendimentos[conversaAberta.id] ?? null : null;

  return (
    <Moldura empresaId={empresaId} area="caixa" contador={esperando}>
      <AvisosNaTela onAbrir={(id) => refAbrir.current(id)} />
      <div className={`caixa ${aberta ? 'com-conversa' : ''} ${verContato ? 'com-contato' : ''}`}>
        <section className="caixa-lista" aria-label="Conversas">
          <div className="lista-cabecalho">
            <div className="lista-titulo">
              <h1>Caixa</h1>
              {eu?.papel === 'vendedor' && <PresencaVendedor empresaId={empresaId} membroId={eu.id} />}
            </div>
            <p className="discreto lista-expediente">
              {nomeEmpresa}
              {expediente && ` · ${descreverExpediente(expediente, fuso).toLowerCase()}`}
              {almoco && ` · almoço ${almoco}`}
            </p>
            <AlertasGestao empresaId={empresaId} vendedores={equipe} fuso={fuso} />
            <input type="search" placeholder="Buscar nome ou telefone" aria-label="Buscar conversa" value={busca} onChange={(e) => setBusca(e.target.value)} />
            <div className="filtros" role="tablist" aria-label="Filtrar conversas">
              {filtrosVisiveis.map((f) => (
                <button key={f} role="tab" aria-selected={filtro === f} className={`filtro ${filtro === f ? 'ativo' : ''}`} onClick={() => setFiltro(f)}>
                  {ROTULO_FILTRO[f]}{f !== 'todas' && ` ${contar(f)}`}
                </button>
              ))}
            </div>
          </div>
          {erro && <p role="alert" className="erro">{erro}</p>}
          {carregando && <p className="discreto">Carregando…</p>}
          {!carregando && filtradas.length === 0 && <p className="discreto">Nenhuma conversa aqui. Elas aparecem assim que chegarem mensagens.</p>}
          <ul>
            {filtradas.map((c) => {
              const at = atendimentos[c.id];
              return (
                <li key={c.id}>
                  <button className={`item-conversa ${c.id === aberta ? 'ativo' : ''}`} onClick={() => abrir(c.id)}>
                    <span className="avatar" aria-hidden="true">{iniciais(nomeDoContato(c.contatos))}</span>
                    <span className="item-textos">
                      <span className="linha-topo">
                        <strong>{nomeDoContato(c.contatos)}</strong>
                        <span className="canal-hora">
                          <IconeRede rede={c.rede} />
                          <span className="discreto">{formatarMomento(c.ultima_mensagem_em, fuso)}</span>
                        </span>
                      </span>
                      <span className="previa">{c.ultima_origem && c.ultima_origem !== 'cliente' ? 'Você: ' : ''}{c.ultima_previa}</span>
                      <EtiquetaAtendimento atendimento={at} vendedores={souGestao ? vendedores : []} />
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
        </section>

        <main className="caixa-conversa" aria-label="Mensagens">
          {!conversaAberta && souGestao && (
            <PainelGestao empresaId={empresaId} fuso={fuso} primeiroNome={(meuNome || '').trim().split(/\s+/)[0] ?? ''}
              conversas={conversas} atendimentos={atendimentos} equipe={vendedores} expediente={expediente}
              onAbrir={(id) => refAbrir.current(id)} onFiltrar={(f) => setFiltro(f)} />
          )}
          {!conversaAberta && !souGestao && (
            <PainelInicio empresaId={empresaId} fuso={fuso} membroId={eu?.id ?? null}
              primeiroNome={(meuNome || '').trim().split(/\s+/)[0] ?? ''} conversas={conversas} atendimentos={atendimentos}
              expediente={expediente} onAbrir={(id) => refAbrir.current(id)}
              onFiltrar={(f) => setFiltro(f === 'atendimento' || f === 'fila' ? 'minhas' : f)} />
          )}
          {conversaAberta && (
            <>
              <header className="cabecalho-conversa">
                <button className="link voltar-lista" onClick={() => abrir(null)}>← Conversas</button>
                <div className="cabecalho-textos">
                  <strong className="conversa-nome">{nomeDoContato(conversaAberta.contatos)}</strong>
                  <span className="discreto">
                    {formatarTelefone(conversaAberta.contatos?.telefone)} · <IconeRede rede={conversaAberta.rede} comNome />
                  </span>
                  <LinhaAtendimento atendimento={atendimentoAberto} membroId={eu?.id ?? null} vendedores={vendedores} fuso={fuso} />
                </div>
                <AcoesAtendimento atendimento={atendimentoAberto} souGestao={souGestao} membroId={eu?.id ?? null}
                  vendedores={vendedores} onMudou={() => setRecarga((r) => r + 1)} />
                <button className="secundario botao-contato" aria-pressed={verContato} onClick={() => setVerContato((v) => !v)}>Contato</button>
              </header>
              <CartaoResumo key={atendimentoAberto?.id ?? 'sem'} atendimentoId={atendimentoAberto?.id ?? null} />
              <div className="mensagens">
                {linhaDoTempo.map((item) => (item.tipo === 'mensagem'
                  ? <BalaoMensagem key={item.m.id} m={item.m} fuso={fuso} equipe={equipe} nomeIa={nomeIa} />
                  : <BalaoNota key={item.n.id} n={item.n} fuso={fuso} equipe={equipe} />))}
                {envios.map((e) => (
                  <article key={e.id} className={`balao saida origem-vendedor ${e.status === 'falhou' || e.status === 'bloqueado' ? 'envio-falhou' : 'envio-pendente'}`}>
                    <span className="autor">{equipe.find((m) => m.id === e.autor_membro_id)?.nome ?? 'Vendedor'}</span>
                    {e.tipo && e.tipo !== 'texto' && (
                      <span className="midia-aviso">{({ imagem: '📷 Foto', video: '🎥 Vídeo', audio: '🎤 Áudio', documento: `📄 ${e.midia_nome ?? 'Documento'}` } as const)[e.tipo]}</span>
                    )}
                    {e.texto && <p>{e.texto}</p>}
                    <span className={`status-envio ${e.status === 'falhou' || e.status === 'bloqueado' ? 'erro' : 'discreto'}`}>
                      {ROTULO_ENVIO[e.status]}{e.erro && e.status === 'falhou' ? ` · ${e.erro}` : ''}
                    </span>
                    {(e.status === 'falhou' || e.status === 'bloqueado') && e.autor_membro_id === eu?.id && (
                      <span className="acoes">
                        {e.status === 'falhou' && (
                          <button className="link" onClick={() => void reenviar(e.id).then((falha) => {
                            if (falha) setErro(falha);
                            setRecargaConversa((r) => r + 1);
                          })}>Reenviar</button>
                        )}
                        <button className="link" onClick={() => void editarEnvio(e).then((falha) => {
                          if (falha) setErro(falha);
                          setVersaoRascunho((v) => v + 1);
                          setRecargaConversa((r) => r + 1);
                        })}>Editar</button>
                      </span>
                    )}
                  </article>
                ))}
                <div ref={fim} />
              </div>
              <Compositor key={`${conversaAberta.id}-${versaoRascunho}`} conversaId={conversaAberta.id} empresaId={empresaId} atendimento={atendimentoAberto}
                membroId={eu?.id ?? null} equipe={equipe} onMudou={() => setRecargaConversa((r) => r + 1)}
                respostas={respostas} nomeCliente={conversaAberta.contatos?.nome || conversaAberta.contatos?.nome_whatsapp}
                assinatura={previaAssinatura(meuNome, assinar)} />
            </>
          )}
        </main>

        {conversaAberta && (
          <PainelContato key={conversaAberta.id} conversaId={conversaAberta.id} rede={conversaAberta.rede} equipe={equipe} fuso={fuso}
            aoFechar={() => setVerContato(false)} />
        )}
      </div>
    </Moldura>
  );
}

const ROTULO_TIPO: Record<string, string> = {
  audio: 'Áudio', imagem: 'Imagem', video: 'Vídeo', documento: 'Documento', figurinha: 'Figurinha',
  localizacao: 'Localização', contato: 'Contato', outro: 'Anexo',
};

/** Mídia por URL assinada de curta duração (bucket privado). */
function Midia({ m }: { m: Mensagem }) {
  const [url, setUrl] = useState<string | null>(null);

  useEffect(() => {
    if (m.midia_status !== 'ok' || !m.midia_path) return;
    let ativo = true;
    supabase.storage.from('midia').createSignedUrl(m.midia_path, 3600).then(
      ({ data }) => {
        if (ativo) setUrl(data?.signedUrl ?? null);
      },
      () => undefined,
    );
    return () => {
      ativo = false;
    };
  }, [m.midia_status, m.midia_path]);

  if (m.tipo === 'texto') return null;
  const rotulo = ROTULO_TIPO[m.tipo] ?? 'Anexo';
  if (m.midia_status === 'pendente') return <span className="midia-aviso">{rotulo} · carregando…</span>;
  if (m.midia_status === 'falhou' || m.midia_status === 'ignorada') {
    return <span className="midia-aviso" title={m.midia_erro ?? undefined}>{rotulo} · não disponível</span>;
  }
  if (m.midia_status === 'nenhuma' || !url) return <span className="midia-aviso">{rotulo}</span>;
  if (m.tipo === 'audio') return <audio controls preload="none" src={url} aria-label="Áudio da mensagem" />;
  if (m.tipo === 'imagem' || m.tipo === 'figurinha') {
    return (
      <a href={url} target="_blank" rel="noreferrer">
        <img className={m.tipo === 'figurinha' ? 'figurinha' : 'imagem'} src={url} alt={rotulo} loading="lazy" />
      </a>
    );
  }
  if (m.tipo === 'video') return <video controls preload="none" src={url} className="imagem" />;
  return (
    <a className="anexo" href={url} target="_blank" rel="noreferrer">
      📄 {m.midia_nome || rotulo}
    </a>
  );
}

function EtiquetaAtendimento({ atendimento, vendedores }: { atendimento: Atendimento | undefined; vendedores: { id: string; nome: string }[] }) {
  if (!atendimento) return null;
  const nome = vendedores.find((v) => v.id === atendimento.responsavel_id)?.nome;
  return (
    <span className={`etiqueta status-${atendimento.status}`}>
      {ROTULO_ATENDIMENTO[atendimento.status]}
      {nome && ` · ${nome}`}
    </span>
  );
}

type Pessoa = { id: string; nome: string };

function BalaoMensagem({ m, fuso, equipe, nomeIa }: { m: Mensagem; fuso: string; equipe: Pessoa[]; nomeIa: string | null }) {
  const autor = rotuloAutor(m.origem, nomeIa, equipe.find((x) => x.id === m.autor_membro_id)?.nome);
  const texto = m.origem === 'cliente' ? m.texto : tirarAssinatura(m.texto, autor);
  return (
    <article className={`balao ${m.direcao} origem-${m.origem}`}>
      {m.origem !== 'cliente' && <span className="autor">{autor}</span>}
      <Midia m={m} />
      {texto && <p className={m.apagada_em ? 'apagada' : undefined}>{texto}</p>}
      <span className="hora">
        {m.apagada_em && 'apagada pelo remetente · '}
        {formatarMomento(m.enviada_em, fuso)}
      </span>
    </article>
  );
}

function BalaoNota({ n, fuso, equipe }: { n: Nota; fuso: string; equipe: Pessoa[] }) {
  const nome = (id: string) => equipe.find((m) => m.id === id)?.nome ?? 'membro';
  return (
    <article className="balao nota-interna">
      <span className="autor">Nota interna · {nome(n.autor_membro_id)}</span>
      <p>{n.texto}</p>
      {n.mencoes.length > 0 && <span className="discreto">Avisou: {n.mencoes.map((id) => `@${nome(id)}`).join(', ')}</span>}
      <span className="hora">{formatarMomento(n.criado_em, fuso)}</span>
    </article>
  );
}
