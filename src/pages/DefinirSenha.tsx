import { useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '../lib/supabase';

/** Página do link de convite: a pessoa escolhe a senha e entra. */
export function DefinirSenha({ sessao }: { sessao: Session | null }) {
  const navegar = useNavigate();
  const [senha, setSenha] = useState('');
  const [confirmacao, setConfirmacao] = useState('');
  const [erro, setErro] = useState<string | null>(null);
  const [salvando, setSalvando] = useState(false);

  if (!sessao) {
    return (
      <main className="centro">
        <div className="cartao">
          <h1 className="marca">Chat Closer</h1>
          <p>Este link expirou ou já foi usado. Peça um novo convite ao administrador da sua empresa.</p>
        </div>
      </main>
    );
  }

  async function salvar(evento: FormEvent) {
    evento.preventDefault();
    setErro(null);
    if (senha.length < 8) return setErro('A senha precisa ter pelo menos 8 caracteres.');
    if (senha !== confirmacao) return setErro('As senhas não conferem.');
    setSalvando(true);
    try {
      const { error } = await supabase.auth.updateUser({ password: senha });
      if (error) setErro('Não foi possível salvar a senha. Tente outra.');
      else navegar('/', { replace: true });
    } finally {
      setSalvando(false);
    }
  }

  return (
    <main className="centro">
      <form className="cartao" onSubmit={salvar} aria-label="Definir senha">
        <h1 className="marca">Chat Closer</h1>
        <p>Bem-vindo! Escolha sua senha para {sessao.user.email}.</p>
        <label>
          Nova senha
          <input type="password" autoComplete="new-password" required value={senha} onChange={(e) => setSenha(e.target.value)} />
        </label>
        <label>
          Repita a senha
          <input type="password" autoComplete="new-password" required value={confirmacao} onChange={(e) => setConfirmacao(e.target.value)} />
        </label>
        {erro && <p role="alert" className="erro">{erro}</p>}
        <button type="submit" disabled={salvando}>{salvando ? 'Salvando…' : 'Salvar e entrar'}</button>
      </form>
    </main>
  );
}
