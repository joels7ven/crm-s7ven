import { useEffect, useMemo, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { ROTULO_ORIGEM, formatarMomento, formatarTelefone, nomeDoContato, type Origem } from '../lib/caixa';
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

/** Caixa espelho (P1): somente leitura, em tempo real. Admin e gestor (o banco decide, R-04). */
export function Caixa() {
  const { empresaId = '' } = useParams();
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
        const [empresa, lista] = await Promise.all([
          supabase.from('empresas').select('nome, fuso').eq('id', empresaId).maybeSingle(),
          supabase.from('conversas').select(CAMPOS_CONVERSA).eq('empresa_id', empresaId)
            .order('ultima_mensagem_em', { ascending: false, nullsFirst: false }).limit(200),
        ]);
        if (!ativo) return;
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
      .subscribe();
    return () => {
      ativo = false;
      void supabase.removeChannel(canal);
    };
  }, [empresaId]);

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

  const filtradas = useMemo(() => {
    const termo = busca.trim().toLowerCase();
    if (!termo) return conversas;
    const digitos = termo.replace(/\D/g, '');
    return conversas.filter((c) =>
      nomeDoContato(c.contatos).toLowerCase().includes(termo) ||
      (digitos.length >= 3 && (c.contatos?.telefone ?? '').includes(digitos)));
  }, [busca, conversas]);

  const conversaAberta = conversas.find((c) => c.id === aberta) ?? null;

  function abrir(id: string | null) {
    if (id === aberta) return;
    setMensagens([]);
    setAberta(id);
  }

  return (
    <main className="pagina larga">
      <Topo voltar />
      <h1>Caixa {nomeEmpresa && <span className="discreto">· {nomeEmpresa}</span>}</h1>
      <p className="aviso-leitura">Espelho do WhatsApp da loja, somente leitura. As respostas continuam pelo fluxo atual.</p>
      {erro && <p role="alert" className="erro">{erro}</p>}
      <div className={`caixa ${aberta ? 'com-conversa' : ''}`}>
        <aside className="caixa-lista" aria-label="Conversas">
          <input type="search" placeholder="Buscar por nome ou telefone" aria-label="Buscar conversa" value={busca} onChange={(e) => setBusca(e.target.value)} />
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
