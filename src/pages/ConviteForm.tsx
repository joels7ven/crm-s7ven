import { useState, type FormEvent } from 'react';
import { PAPEIS, ROTULO_PAPEL, type Papel } from '../lib/papeis';
import { emailValido } from '../lib/texto';
import { enviarConvite } from '../lib/convites';

/** Formulário de convite usado pelo painel S7ven (primeiro admin) e pela tela de equipe. */
export function ConviteForm({ empresaId, papelInicial = 'vendedor', aoEnviar }: {
  empresaId: string;
  papelInicial?: Papel;
  aoEnviar?: () => void;
}) {
  const [email, setEmail] = useState('');
  const [papel, setPapel] = useState<Papel>(papelInicial);
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  const [enviando, setEnviando] = useState(false);

  async function enviar(evento: FormEvent) {
    evento.preventDefault();
    setAviso(null);
    if (!emailValido(email)) return setAviso({ tipo: 'erro', texto: 'Confira o e-mail.' });
    setEnviando(true);
    try {
      const r = await enviarConvite(empresaId, email, papel);
      if (!r.ok) setAviso({ tipo: 'erro', texto: r.erro });
      else {
        setAviso({
          tipo: 'ok',
          texto: r.jaTemConta
            ? 'Convite registrado. Essa pessoa já tem conta: o acesso aparece no próximo login dela.'
            : 'Convite enviado por e-mail.',
        });
        setEmail('');
        aoEnviar?.();
      }
    } finally {
      setEnviando(false);
    }
  }

  return (
    <form className="linha-form" onSubmit={enviar} aria-label="Convidar pessoa">
      <input type="email" placeholder="e-mail da pessoa" aria-label="E-mail" required value={email} onChange={(e) => setEmail(e.target.value)} />
      <select aria-label="Papel" value={papel} onChange={(e) => setPapel(e.target.value as Papel)}>
        {PAPEIS.map((p) => <option key={p} value={p}>{ROTULO_PAPEL[p]}</option>)}
      </select>
      <button type="submit" disabled={enviando}>{enviando ? 'Enviando…' : 'Convidar'}</button>
      {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}
    </form>
  );
}
