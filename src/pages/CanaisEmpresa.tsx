import { useEffect, useState, type FormEvent } from 'react';
import { supabase, supabaseUrl } from '../lib/supabase';
import { formatarMomento, situacaoCanal } from '../lib/caixa';
import { mensagemDeErro } from '../lib/texto';

type Saude = {
  canal_id: string;
  nome: string;
  sessao: string;
  ativo: boolean;
  status_sessao: string | null;
  ultimo_evento_em: string | null;
  ultima_mensagem_em: string | null;
  ultimo_erro_em: string | null;
  ultimo_erro: string | null;
  eventos_24h: number;
  erros_24h: number;
};

export function urlWebhook(canalId: string): string {
  return `${supabaseUrl.replace(/\/+$/, '')}/functions/v1/waha-entrada?canal=${canalId}`;
}

/** Canais de uma empresa no painel S7ven: saúde (sem conteúdo de cliente, R-03), cadastro e liga/desliga. */
export function CanaisEmpresa({ empresaId, fuso }: { empresaId: string; fuso: string }) {
  const [canais, setCanais] = useState<Saude[]>([]);
  const [versao, setVersao] = useState(0);
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  const [salvando, setSalvando] = useState(false);
  const [form, setForm] = useState({ nome: 'WhatsApp da loja', sessao: '', url: 'https://', hmac: '', api: '' });

  useEffect(() => {
    let ativo = true;
    supabase.rpc('saude_canais', { p_empresa: empresaId }).then(
      ({ data, error }) => {
        if (!ativo) return;
        if (error) setAviso({ tipo: 'erro', texto: mensagemDeErro(error, 'Não foi possível carregar os canais.') });
        else setCanais((data ?? []) as Saude[]);
      },
      () => undefined,
    );
    return () => {
      ativo = false;
    };
  }, [empresaId, versao]);

  async function cadastrar(evento: FormEvent) {
    evento.preventDefault();
    setAviso(null);
    setSalvando(true);
    try {
      const { error } = await supabase.rpc('plataforma_criar_canal_waha', {
        p_empresa: empresaId, p_nome: form.nome, p_sessao: form.sessao, p_url_base: form.url,
        p_segredo_hmac_ref: form.hmac, p_segredo_api_ref: form.api,
      });
      if (error) setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
      else {
        setAviso({ tipo: 'ok', texto: 'Canal cadastrado. Copie a URL do webhook abaixo para a sessão da WAHA.' });
        setVersao((v) => v + 1);
      }
    } finally {
      setSalvando(false);
    }
  }

  async function alternar(c: Saude) {
    setAviso(null);
    const { error } = await supabase.rpc('plataforma_definir_canal_ativo', { p_canal: c.canal_id, p_ativo: !c.ativo });
    if (error) setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
    else setVersao((v) => v + 1);
  }

  // Nomes de secret: só maiúsculas, números e _. Limpa crase, espaço e caracteres invisíveis ao colar.
  const limparNome = (v: string) => v.toUpperCase().replace(/[^A-Z0-9_]/g, '');
  const campo = (chave: keyof typeof form) => ({
    value: form[chave],
    onChange: (e: React.ChangeEvent<HTMLInputElement>) => {
      const valor = chave === 'hmac' || chave === 'api' ? limparNome(e.target.value) : e.target.value;
      setForm((f) => ({ ...f, [chave]: valor }));
    },
  });

  return (
    <div className="bloco">
      <h3>Canais</h3>
      {canais.length === 0 && <p className="discreto">Nenhum canal cadastrado.</p>}
      <ul className="lista">
        {canais.map((c) => {
          const s = situacaoCanal(c);
          return (
            <li key={c.canal_id} className="bloco">
              <div className="linha">
                <strong>{c.nome}</strong>
                <span className={`saude saude-${s.nivel}`}>{s.texto}</span>
                <span className="discreto">Sessão {c.sessao}</span>
                <button className="secundario" onClick={() => void alternar(c)}>{c.ativo ? 'Desativar' : 'Ativar'}</button>
              </div>
              <p className="discreto">
                Últimas 24 h: {c.eventos_24h} eventos, {c.erros_24h} com erro
                {c.ultima_mensagem_em && ` · última mensagem ${formatarMomento(c.ultima_mensagem_em, fuso)}`}
              </p>
              {c.ultimo_erro && (
                <p className="discreto">Último erro ({formatarMomento(c.ultimo_erro_em, fuso)}): {c.ultimo_erro}</p>
              )}
              <label>
                URL do webhook (WAHA → Chat Closer)
                <input readOnly value={urlWebhook(c.canal_id)} onFocus={(e) => e.currentTarget.select()} />
              </label>
            </li>
          );
        })}
      </ul>

      <details>
        <summary>Cadastrar canal WAHA</summary>
        <form className="grade-form" onSubmit={cadastrar} aria-label="Cadastrar canal WAHA">
          <label>Nome<input required {...campo('nome')} /></label>
          <label>Sessão na WAHA<input required placeholder="session_…" {...campo('sessao')} /></label>
          <label>Endereço da WAHA<input required placeholder="https://waha.exemplo.com" {...campo('url')} /></label>
          <label>Secret do HMAC (nome)<input required placeholder="WAHA_EP_HMAC" {...campo('hmac')} /></label>
          <label>Secret da chave da API (nome)<input required placeholder="WAHA_EP_API_KEY" {...campo('api')} /></label>
          <p className="discreto">Informe só os <strong>nomes</strong> dos secrets criados no Supabase. Os valores nunca são digitados aqui.</p>
          <button type="submit" disabled={salvando}>{salvando ? 'Salvando…' : 'Cadastrar canal'}</button>
        </form>
      </details>
      {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}
    </div>
  );
}
