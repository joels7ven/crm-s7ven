import { useEffect, useState } from 'react';
import { Link, Navigate, useSearchParams } from 'react-router-dom';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '../lib/supabase';
import { ROTULO_PAPEL, ehPapel } from '../lib/papeis';
import { aceitarConvitesPendentes } from '../lib/convites';
import { Topo } from './Topo';

type Vinculo = { empresa_id: string; papel: string; empresas: { nome: string } | null };

export function Inicio({ sessao }: { sessao: Session }) {
  const [vinculos, setVinculos] = useState<Vinculo[]>([]);
  const [plataforma, setPlataforma] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const [carregando, setCarregando] = useState(true);

  useEffect(() => {
    let ativo = true;
    async function carregar() {
      try {
        await aceitarConvitesPendentes();
        const [membros, equipeS7ven] = await Promise.all([
          supabase.from('membros').select('empresa_id, papel, empresas(nome)').eq('usuario_id', sessao.user.id).eq('ativo', true),
          supabase.from('plataforma_usuarios').select('usuario_id').eq('usuario_id', sessao.user.id).maybeSingle(),
        ]);
        if (!ativo) return;
        if (membros.error) setErro('Não foi possível carregar suas empresas.');
        else setVinculos((membros.data ?? []) as unknown as Vinculo[]);
        setPlataforma(Boolean(equipeS7ven.data));
      } catch {
        if (ativo) setErro('Não foi possível carregar suas empresas.');
      } finally {
        if (ativo) setCarregando(false);
      }
    }
    void carregar();
    return () => {
      ativo = false;
    };
  }, [sessao.user.id]);

  // Login leva direto para a Caixa (design aprovado em 15/12/2026). Com mais de uma empresa, volta para a última usada.
  const [parametros] = useSearchParams();
  const operacionais = vinculos.filter((v) => v.papel === 'admin' || v.papel === 'gestor' || v.papel === 'vendedor');
  if (!carregando && !erro && parametros.get('escolher') !== '1') {
    let ultima: string | null = null;
    try { ultima = window.localStorage.getItem('cc-ultima-empresa'); } catch { /* sem armazenamento */ }
    const destino = operacionais.length === 1 ? operacionais[0] : operacionais.find((v) => v.empresa_id === ultima);
    if (destino) return <Navigate to={`/empresa/${destino.empresa_id}/caixa`} replace />;
    if (operacionais.length === 0 && plataforma) return <Navigate to="/plataforma" replace />;
  }

  return (
    <main className="pagina">
      <Topo />
      {plataforma && (
        <p>
          <Link className="destaque" to="/plataforma">Abrir o painel S7ven →</Link>
        </p>
      )}
      <h1>Suas empresas</h1>
      {carregando && <p>Carregando…</p>}
      {erro && <p role="alert" className="erro">{erro}</p>}
      {!carregando && !erro && vinculos.length === 0 && <p>Nenhuma empresa vinculada a este usuário.</p>}
      <ul className="lista">
        {vinculos.map((v) => (
          <li key={v.empresa_id}>
            <strong>{v.empresas?.nome ?? 'Empresa'}</strong>
            <span className="etiqueta">{ehPapel(v.papel) ? ROTULO_PAPEL[v.papel] : v.papel}</span>
            {(v.papel === 'admin' || v.papel === 'gestor' || v.papel === 'vendedor') && <Link to={`/empresa/${v.empresa_id}/caixa`}>Abrir Caixa</Link>}
            {v.papel === 'admin' && <Link to={`/empresa/${v.empresa_id}/equipe`}>Equipe</Link>}
            {v.papel === 'admin' && <Link to={`/empresa/${v.empresa_id}/escalas`}>Configurações</Link>}
          </li>
        ))}
      </ul>
    </main>
  );
}
