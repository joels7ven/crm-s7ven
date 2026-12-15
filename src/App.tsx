import { useEffect, useState } from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import type { Session } from '@supabase/supabase-js';
import { configuracaoOk, supabase } from './lib/supabase';
import { Caixa } from './pages/Caixa';
import { DefinirSenha } from './pages/DefinirSenha';
import { Entrar } from './pages/Entrar';
import { Equipe } from './pages/Equipe';
import { Escalas } from './pages/Escalas';
import { Inicio } from './pages/Inicio';
import { Plataforma } from './pages/Plataforma';
import { RespostasRapidas } from './pages/RespostasRapidas';
import { Ensaio } from './pages/Ensaio';

export function App() {
  const [sessao, setSessao] = useState<Session | null>(null);
  const [carregando, setCarregando] = useState(true);

  useEffect(() => {
    let ativo = true;
    supabase.auth
      .getSession()
      .then(
        ({ data }) => {
          if (ativo) setSessao(data.session);
        },
        () => undefined,
      )
      .finally(() => {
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

  const protegido = (elemento: React.ReactElement) => (sessao ? elemento : <Navigate to="/entrar" replace />);

  return (
    <Routes>
      <Route path="/entrar" element={sessao ? <Navigate to="/" replace /> : <Entrar />} />
      <Route path="/definir-senha" element={<DefinirSenha sessao={sessao} />} />
      <Route path="/plataforma" element={protegido(<Plataforma />)} />
      <Route path="/empresa/:empresaId/equipe" element={protegido(<Equipe />)} />
      <Route path="/empresa/:empresaId/caixa" element={protegido(<Caixa />)} />
      <Route path="/empresa/:empresaId/escalas" element={protegido(<Escalas />)} />
      <Route path="/empresa/:empresaId/respostas" element={protegido(<RespostasRapidas />)} />
      <Route path="/empresa/:empresaId/ensaio" element={protegido(<Ensaio />)} />
      <Route path="/" element={sessao ? <Inicio sessao={sessao} /> : <Navigate to="/entrar" replace />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}
