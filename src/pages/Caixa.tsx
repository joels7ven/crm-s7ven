import { useEffect, useMemo, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { ROTULO_ORIGEM, formatarMomento, formatarTelefone, nomeDoContato, type Origem } from '../lib/caixa';
import { ROTULO_ATENDIMENTO, descreverExpediente, type StatusExpediente } from '../lib/escalas';
import { AlertasGestao, CAMPOS_ATENDIMENTO, PainelAtendimento, PresencaVendedor, type Atendimento } from './Atendimento';
import { Topo } from './Topo';

type Contato = { nome: string | null; nome_whatsapp: string | null; telefone: string | null };
type Conversa = {
  id: string;
  ultima_mensagem_em: string | null;
  ultima_previa: string | null;
  ultima_origem: Origem | null;
  total_mensagens: number;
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
};

const CAMPOS_CONVERSA = 'id, ultima_mensagem_em, ultima_previa, ultima_origem, total_mensagens, contatos(nome, nome_whatsapp, telefone)';
const CAMPOS_MENSAGEM = 'id, conversa_id, direcao, origem, tipo, texto, midia_status, midia_path, midia_mime, midia_nome, midia_erro, apagada_em, enviada_em';

type Filtro = 'todas' | 'minhas' | 'fila' | 'atendimento';

/** Caixa (P1 espelho + P2 distribuição). Admin/gestor veem tudo; o vendedor vê as conversas dele (o banco decide, R-04, R-42). */
export function Caixa() {
  const { empresaId = '' } = useParams();
  const [eu, setEu] = useState<{ id: string; papel: string } | null>(null);
  const [vendedores, setVendedores] = useState<{ id: string; nome: string }[]>([]);
  const [atendimentos, setAtendimentos] = useState<Record<string, Atendimento>>({});
  const [expediente, setExpediente] = useState<StatusExpediente | null>(null);
  const [filtro, setFiltro] = useState<Filtro>('todas');
  const [recarga, setRecarga] = useState(0);
  const [fuso, setFuso] = useState('America/Cuiaba');
  const [nomeEmpresa, setNomeEmpresa] = useState('');
  const [conversas, setConversas] = useState<Conversa[]>([]);
  const [aberta, setAberta] = useState<string | null>(null);
  const [mensagens, setMensagens] = useState<Mensagem[]>([]);
  const [busca, setBusca] = useState('');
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
          supabase.from('empresas').select('nome, fuso').eq('id', empresaId).maybeSingle(),
          supabase.from('conversas').select(CAMPOS_CONVERSA).eq('empresa_id', empresaId)
            .order('ultima_mensagem_em', { ascending: false, nullsFirst: false }).limit(200),
          supabase.from('membros').select('id, usuario_id, papel').eq('empresa_id', empresaId).eq('ativo', true),
          supabase.from('atendimentos').select(CAMPOS_ATENDIMENTO).eq('empresa_id', empresaId).neq('status', 'finalizado').limit(500),
          supabase.rpc('expediente_agora', { p_empresa: empresaId }),
        ]);
        if (!ativo) return;
        const lista_membros = membros.data ?? [];
        const meu = lista_membros.find((m) => m.usuario_id === usuario.user?.id);
        setEu(meu ? { id: meu.id as string, papel: meu.papel as string } : null);
        const doVendedor = lista_membros.filter((m) => m.papel === 'vendedor');
        const perfis = doVendedor.length
          ? await supabase.from('perfis').select('id, nome, email').in('id', doVendedor.map((m) => m.usuario_id as string))
          : { data: [] };
        if (!ativo) return;
        const nomes = new Map((perfis.data ?? []).map((p) => [p.id as string, (p.nome as string | null) || (p.email as string | null) || 'Vendedor']));
        setVendedores(doVendedor.map((m) => ({ id: m.id as string, nome: nomes.get(m.usuario_id as string) ?? 'Vendedor' })));
        setAtendimentos(Object.fromEntries(((abertos.data ?? []) as Atendimento[]).map((a) => [a.conversa_id, a])));
        setExpediente((exp.data as StatusExpediente | null) ?? null);
        if (empresa.data) {
          setFuso(empresa.data.fuso as string);
          setNomeEmpresa(empresa.data.nome as string);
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

    const canal = supabase
      .channel(`caixa-conversas-${empresaId}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'conversas', filter: `empresa_id=eq.${empresaId}` }, (mudanca) => {
        const id = (mudanca.new as { id?: string }).id;
        if (!id) return;
        void supabase.from('conversas').select(CAMPOS_CONVERSA).eq('id', id).maybeSingle().then(
          ({ data }) => {
            if (!ativo || !data) return;
            const nova = data as unknown as Conversa;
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
        setAtendimentos((atual) => {
          const copia = { ...atual };
          if (a.status === 'finalizado') delete copia[a.conversa_id];
          else copia[a.conversa_id] = a;
          return copia;
        });
      })
      .subscribe();
    return () => {
      ativo = false;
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
    const canal = supabase
      .channel(`caixa-mensagens-${aberta}`)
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
  }, [aberta]);

  useEffect(() => {
    fim.current?.scrollIntoView({ block: 'end' });
  }, [mensagens.length]);

  const souGestao = eu?.papel === 'admin' || eu?.papel === 'gestor';

  const filtradas = useMemo(() => {
    const termo = busca.trim().toLowerCase();
    const porFiltro = conversas.filter((c) => {
      const a = atendimentos[c.id];
      if (filtro === 'minhas') return a?.responsavel_id === eu?.id;
      if (filtro === 'fila') return a?.status === 'fila' || a?.status === 'fora_expediente';
      if (filtro === 'atendimento') return a?.status === 'em_atendimento' || a?.status === 'aguardando_cliente';
      return true;
    });
    if (!termo) return porFiltro;
    const digitos = termo.replace(/\D/g, '');
    return porFiltro.filter((c) =>
      nomeDoContato(c.contatos).toLowerCase().includes(termo) ||
      (digitos.length >= 3 && (c.contatos?.telefone ?? '').includes(digitos)));
  }, [busca, conversas, atendimentos, filtro, eu?.id]);

  const conversaAberta = conversas.find((c) => c.id === aberta) ?? null;

  function abrir(id: string | null) {
    if (id === aberta) return;
    setMensagens([]);
    setAberta(id);
  }

  return (
    <main className="pagina larga">
      <Topo voltar />
      <div className="cabecalho-caixa">
        <h1>Caixa {nomeEmpresa && <span className="discreto">· {nomeEmpresa}</span>}</h1>
        {expediente && <span className={`etiqueta-status ${expediente.aberta ? 'aberta' : 'fechada'}`}>{descreverExpediente(expediente, fuso)}</span>}
        {eu?.papel === 'vendedor' && <PresencaVendedor empresaId={empresaId} membroId={eu.id} />}
      </div>
      <p className="aviso-leitura">Espelho do WhatsApp da loja, somente leitura. As respostas continuam pelo fluxo atual.</p>
      {souGestao && <AlertasGestao empresaId={empresaId} vendedores={vendedores} fuso={fuso} />}
      {erro && <p role="alert" className="erro">{erro}</p>}
      <div className={`caixa ${aberta ? 'com-conversa' : ''}`}>
        <aside className="caixa-lista" aria-label="Conversas">
          <input type="search" placeholder="Buscar por nome ou telefone" aria-label="Buscar conversa" value={busca} onChange={(e) => setBusca(e.target.value)} />
          <div className="filtros" role="tablist" aria-label="Filtrar conversas">
            {(souGestao ? (['todas', 'fila', 'atendimento'] as Filtro[]) : (['minhas', 'todas', 'fila'] as Filtro[])).map((f) => (
              <button key={f} role="tab" aria-selected={filtro === f} className={`filtro ${filtro === f ? 'ativo' : ''}`} onClick={() => setFiltro(f)}>
                {{ todas: 'Todas', minhas: 'Minhas', fila: 'Na fila', atendimento: 'Em atendimento' }[f]}
                {f === 'fila' && ` (${Object.values(atendimentos).filter((a) => a.status === 'fila' || a.status === 'fora_expediente').length})`}
              </button>
            ))}
          </div>
          {carregando && <p>Carregando…</p>}
          {!carregando && filtradas.length === 0 && <p className="discreto">Nenhuma conversa ainda. Elas aparecem aqui assim que chegarem mensagens.</p>}
          <ul>
            {filtradas.map((c) => (
              <li key={c.id}>
                <button className={`item-conversa ${c.id === aberta ? 'ativo' : ''}`} onClick={() => abrir(c.id)}>
                  <span className="linha-topo">
                    <strong>{nomeDoContato(c.contatos)}</strong>
                    <span className="discreto">{formatarMomento(c.ultima_mensagem_em, fuso)}</span>
                  </span>
                  <span className="previa">{c.ultima_origem && c.ultima_origem !== 'cliente' ? '↩ ' : ''}{c.ultima_previa}</span>
                  <EtiquetaAtendimento atendimento={atendimentos[c.id]} vendedores={souGestao ? vendedores : []} />
                </button>
              </li>
            ))}
          </ul>
        </aside>

        <section className="caixa-conversa" aria-label="Mensagens">
          {!conversaAberta && <p className="discreto centro-texto">Escolha uma conversa.</p>}
          {conversaAberta && (
            <>
              <header className="cabecalho-conversa">
                <button className="link voltar-lista" onClick={() => abrir(null)}>← Conversas</button>
                <strong>{nomeDoContato(conversaAberta.contatos)}</strong>
                <span className="discreto">{formatarTelefone(conversaAberta.contatos?.telefone)}</span>
              </header>
              <PainelAtendimento atendimento={atendimentos[conversaAberta.id] ?? null} souGestao={souGestao} membroId={eu?.id ?? null}
                vendedores={vendedores} onMudou={() => setRecarga((r) => r + 1)} />
              <div className="mensagens">
                {mensagens.map((m) => (
                  <article key={m.id} className={`balao ${m.direcao} origem-${m.origem}`}>
                    {m.origem !== 'cliente' && <span className="autor">{ROTULO_ORIGEM[m.origem]}</span>}
                    <Midia m={m} />
                    {m.texto && <p className={m.apagada_em ? 'apagada' : undefined}>{m.texto}</p>}
                    <span className="hora">
                      {m.apagada_em && 'apagada pelo remetente · '}
                      {formatarMomento(m.enviada_em, fuso)}
                    </span>
                  </article>
                ))}
                <div ref={fim} />
              </div>
            </>
          )}
        </section>
      </div>
    </main>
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
