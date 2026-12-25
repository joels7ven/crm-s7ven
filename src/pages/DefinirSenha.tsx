import { useState, type FormEvent } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import type { EmailOtpType, Session } from '@supabase/supabase-js';
import { supabase } from '../lib/supabase';

const TIPOS_ACEITOS: EmailOtpType[] = ['invite', 'recovery', 'signup', 'magiclink', 'email_change'];

const TEXTO_POR_TIPO: Partial<Record<EmailOtpType, string>> = {
  invite: 'Você foi convidado para o Chat Closer.',
  recovery: 'Vamos criar uma nova senha para você.',
  signup: 'Vamos confirmar o seu e-mail.',
  magiclink: 'Seu acesso ao Chat Closer está pronto.',
  email_change: 'Vamos confirmar o seu novo e-mail.',
};
/** Tipos que terminam com a pessoa escolhendo uma senha; os outros só entram no app. */
const PEDE_SENHA: EmailOtpType[] = ['invite', 'recovery'];

/**
 * Página do link de convite e de "esqueci a senha".
 * O e-mail traz token_hash + type. O código só é validado quando a pessoa clica em "Continuar",
 * para que os robôs de segurança dos provedores de e-mail (que abrem links sozinhos) não gastem o link.
 */
export function DefinirSenha({ sessao }: { sessao: Session | null }) {
  const navegar = useNavigate();
  const [parametros] = useSearchParams();
  const tokenHash = parametros.get('token_hash');
  const tipo = parametros.get('type') as EmailOtpType | null;
  const linkValido = Boolean(tokenHash && tipo && TIPOS_ACEITOS.includes(tipo));

  const [senha, setSenha] = useState('');
  const [confirmacao, setConfirmacao] = useState('');
  const [erro, setErro] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState(false);

  async function validarLink() {
    if (!tokenHash || !tipo) return;
    setErro(null);
    setOcupado(true);
    try {
      const { error } = await supabase.auth.verifyOtp({ token_hash: tokenHash, type: tipo });
      if (error) setErro('Este link expirou ou já foi usado. Peça um novo convite ou use "Esqueci minha senha".');
      else navegar(PEDE_SENHA.includes(tipo) ? '/definir-senha' : '/', { replace: true });
    } finally {
      setOcupado(false);
    }
  }

  async function salvar(evento: FormEvent) {
    evento.preventDefault();
    setErro(null);
    if (senha.length < 8) return setErro('A senha precisa ter pelo menos 8 caracteres.');
    if (senha !== confirmacao) return setErro('As senhas não conferem.');
    setOcupado(true);
    try {
      const { error } = await supabase.auth.updateUser({ password: senha });
      if (error) setErro('Não foi possível salvar a senha. Tente outra.');
      else navegar('/', { replace: true });
    } finally {
      setOcupado(false);
    }
  }

  if (!sessao) {
    return (
      <main className="centro">
        <div className="cartao">
          <h1 className="marca"><span className="logo-clozr" role="img" aria-label="Clozr" style={{ height: 44 }} /></h1>
          {linkValido ? (
            <>
              <p>{(tipo && TEXTO_POR_TIPO[tipo]) ?? 'Vamos continuar.'}</p>
              <button onClick={() => void validarLink()} disabled={ocupado}>{ocupado ? 'Validando…' : 'Continuar'}</button>
            </>
          ) : (
            <p>Este link expirou ou já foi usado. Peça um novo convite ao administrador da sua empresa.</p>
          )}
          {erro && <p role="alert" className="erro">{erro}</p>}
        </div>
      </main>
    );
  }

  return (
    <main className="centro">
      <form className="cartao" onSubmit={salvar} aria-label="Definir senha">
        <h1 className="marca"><span className="logo-clozr" role="img" aria-label="Clozr" style={{ height: 44 }} /></h1>
        <p>Escolha sua senha para {sessao.user.email}.</p>
        <label>
          Nova senha
          <input type="password" autoComplete="new-password" required value={senha} onChange={(e) => setSenha(e.target.value)} />
        </label>
        <label>
          Repita a senha
          <input type="password" autoComplete="new-password" required value={confirmacao} onChange={(e) => setConfirmacao(e.target.value)} />
        </label>
        {erro && <p role="alert" className="erro">{erro}</p>}
        <button type="submit" disabled={ocupado}>{ocupado ? 'Salvando…' : 'Salvar e entrar'}</button>
      </form>
    </main>
  );
}
