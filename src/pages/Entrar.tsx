import { useState, type FormEvent } from 'react';
import { supabase } from '../lib/supabase';

export function Entrar() {
  const [email, setEmail] = useState('');
  const [senha, setSenha] = useState('');
  const [erro, setErro] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);

  async function esqueci() {
    setErro(null);
    if (!email) return setErro('Digite seu e-mail para receber o link.');
    const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo: `${window.location.origin}/definir-senha` });
    setErro(error ? 'Não foi possível enviar o link agora.' : 'Se o e-mail estiver cadastrado, o link chega em instantes.');
  }

  async function entrar(evento: FormEvent) {
    evento.preventDefault();
    setErro(null);
    setEnviando(true);
    try {
      const { error } = await supabase.auth.signInWithPassword({ email, password: senha });
      if (error) setErro('E-mail ou senha incorretos.');
    } finally {
      setEnviando(false);
    }
  }

  return (
    <main className="centro">
      <form className="cartao" onSubmit={entrar} aria-label="Entrar no Clozr">
        <h1 className="marca"><span className="logo-clozr" role="img" aria-label="Clozr" style={{ height: 44 }} /></h1>
        <label>
          E-mail
          <input type="email" autoComplete="email" required value={email} onChange={(e) => setEmail(e.target.value)} />
        </label>
        <label>
          Senha
          <input type="password" autoComplete="current-password" required value={senha} onChange={(e) => setSenha(e.target.value)} />
        </label>
        {erro && <p role="alert" className="erro">{erro}</p>}
        <button type="submit" disabled={enviando}>{enviando ? 'Entrando…' : 'Entrar'}</button>
        <button type="button" className="link" onClick={() => void esqueci()}>Esqueci minha senha</button>
      </form>
    </main>
  );
}
