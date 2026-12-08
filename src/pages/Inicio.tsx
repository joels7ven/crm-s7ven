import { useEffect, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '../lib/supabase';
import { ROTULO_PAPEL, ehPapel } from '../lib/papeis';

type Vinculo = { empresa_id: string; papel: string; empresas: { nome: string } | null };

export function Inicio({ sessao }: { sessao: Session }) {
  const [vinculos, setVinculos] = useState<Vinculo[]>([]);
  const [erro, setErro] = useState<string | null>(null);

  useEffect(() => {
    let ativo = true;
    supabase
      .from('membros')
      .select('empresa_id, papel, empresas(nome)')
      .eq('usuario_id', sessao.user.id)
      .eq('ativo', true)
      .then(
        ({ data, error }) => {
          if (!ativo) return;
          if (error) setErro('Não foi possível carregar suas empresas.');
          else setVinculos((data ?? []) as unknown as Vinculo[]);
        },
        () => ativo && setErro('Não foi possível carregar suas empresas.'),
      );
    return () => {
      ativo = false;
    };
  }, [sessao.user.id]);

  return (
    <main className="pagina">
      <header className="topo">
        <span className="marca">Chat Closer</span>
        <button onClick={() => void supabase.auth.signOut()}>Sair</button>
      </header>
      <h1>Suas empresas</h1>
      {erro && <p role="alert" className="erro">{erro}</p>}
      {vinculos.length === 0 && !erro && <p>Nenhuma empresa vinculada a este usuário.</p>}
      <ul>
        {vinculos.map((v) => (
          <li key={v.empresa_id}>
            {v.empresas?.nome ?? v.empresa_id} — {ehPapel(v.papel) ? ROTULO_PAPEL[v.papel] : v.papel}
          </li>
        ))}
      </ul>
    </main>
  );
}
