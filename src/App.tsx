import { useEffect, useState } from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import type { Session } from '@supabase/supabase-js';
import { configuracaoOk, supabase } from './lib/supabase';
import { Entrar } from './pages/Entrar';
import { Inicio } from './pages/Inicio';

export function App() {
  const [sessao, setSessao] = useState<Session | null>(null);
  const [carregando, setCarregando] = useState(true);

  useEffect(() => {
    let ativo = true;
    supabase.auth.getSession().then(
      ({ data }) => {
        if (ativo) setSessao(data.session);
      },
      () => undefined,
    ).finally(() => {
      if (ativo) setCarregando(false);
    });
    const { data } = supabase.auth.onAuthStateChange((_evento, nova) => setSessao(nova));
    return () => {
      ativo = false;
      data.subscription.unsubscribe();
    };
  }, []);

  if (!configuracaoOk) {
    return (
      <main className="centro">
        <p>Configuração ausente: defina VITE_SUPABASE_URL e VITE_SUPABASE_PUBLISHABLE_KEY.</p>
      </main>
    );
  }
  if (carregando) return <main className="centro">Carregando…</main>;

  return (
    <Routes>
      <Route path="/entrar" element={sessao ? <Navigate to="/" replace /> : <Entrar />} />
      <Route path="/*" element={sessao ? <Inicio sessao={sessao} /> : <Navigate to="/entrar" replace />} />
    </Routes>
  );
}
