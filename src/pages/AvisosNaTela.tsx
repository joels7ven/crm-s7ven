import { useEffect, useState } from 'react';
import { iniciais, ouvirAvisos, type Aviso } from '../lib/notificacoes';
import { IconeRede } from './IconeRede';
import { supabase } from '../lib/supabase';

function AvatarAviso({ aviso }: { aviso: Aviso }) {
  const [foto, setFoto] = useState<string | null>(null);
  useEffect(() => {
    if (aviso.tipo === 'alerta' || aviso.rede !== 'whatsapp' || !aviso.conversaId) return;
    let ativo = true;
    void supabase.functions.invoke('foto-contato', { body: { conversa_id: aviso.conversaId } }).then(
      ({ data, error }) => {
        if (ativo && !error && typeof data?.foto === 'string' && data.foto.startsWith('https://')) setFoto(data.foto as string);
      }, () => undefined);
    return () => { ativo = false; };
  }, [aviso.conversaId, aviso.rede, aviso.tipo]);
  return foto ? <img className="aviso-foto" src={foto} alt="" referrerPolicy="no-referrer" onError={() => setFoto(null)} />
    : <>{aviso.tipo === 'alerta' ? '⚠' : iniciais(aviso.nome)}</>;
}

/** Cartões de aviso no canto inferior direito (some em 7 s; clique abre a conversa). */
export function AvisosNaTela({ onAbrir }: { onAbrir: (conversaId: string) => void }) {
  const [avisos, setAvisos] = useState<Aviso[]>([]);

  useEffect(() => ouvirAvisos((a) => {
    setAvisos((atual) => [a, ...atual.filter((x) => x.id !== a.id)].slice(0, 4));
    window.setTimeout(() => setAvisos((atual) => atual.filter((x) => x.id !== a.id)), 7000);
  }), []);

  if (avisos.length === 0) return null;
  return (
    <div className="avisos-tela" aria-live="polite">
      {avisos.map((a) => (
        <div key={a.id} className={`aviso-cartao aviso-${a.tipo}`} role="status">
          <button
            type="button"
            className="aviso-corpo"
            onClick={() => {
              if (a.conversaId) onAbrir(a.conversaId);
              setAvisos((atual) => atual.filter((x) => x.id !== a.id));
            }}
          >
            <span className="aviso-avatar" aria-hidden="true">
              <AvatarAviso key={a.id} aviso={a} />
              {a.rede && <span className="aviso-rede"><IconeRede rede={a.rede} tamanho={16} /></span>}
            </span>
            <span className="aviso-textos">
              <strong>{a.titulo}</strong>
              <span>{a.texto}</span>
            </span>
          </button>
          <button type="button" className="aviso-fechar" aria-label="Fechar aviso"
            onClick={() => setAvisos((atual) => atual.filter((x) => x.id !== a.id))}>×</button>
        </div>
      ))}
    </div>
  );
}
