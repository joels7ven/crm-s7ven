import { Link } from 'react-router-dom';
import { supabase } from '../lib/supabase';

export function Topo({ voltar }: { voltar?: boolean }) {
  return (
    <header className="topo">
      <span className="marca">Chat Closer</span>
      <nav className="acoes">
        {voltar && <Link to="/">Início</Link>}
        <button className="secundario" onClick={() => void supabase.auth.signOut()}>Sair</button>
      </nav>
    </header>
  );
}
