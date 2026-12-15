import { useEffect, useState, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { iniciais } from '../lib/notificacoes';
import { mensagemDeErro } from '../lib/texto';
import { ControlesAvisos, SeletorTema, useAvisos, useTemaPessoal } from './Topo';

export type AreaMenu = 'caixa' | 'respostas' | 'ensaio' | 'equipe' | 'loja';

type Eu = { id: string; papel: string; nome_exibicao: string | null };

const ICONES: Record<AreaMenu | 'plataforma', ReactNode> = {
  caixa: <path d="M4 5h16v11H8l-4 4z" />,
  respostas: <path d="M13 3L5 14h6l-1 7 8-11h-6z" />,
  ensaio: <path d="M9 3h6M10 3v6l-5 9a2 2 0 0 0 2 3h10a2 2 0 0 0 2-3l-5-9V3M7.5 15h9" />,
  equipe: <path d="M9 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM3 20a6 6 0 0 1 12 0M16 5a3 3 0 0 1 0 6M18 14a5 5 0 0 1 3 6" />,
  loja: <path d="M4 10h16M5 10l1-5h12l1 5M6 10v10h12V10M10 20v-5h4v5" />,
  plataforma: <path d="M12 3l8 4v5c0 5-3.5 8-8 9-4.5-1-8-4-8-9V7z" />,
};

function Icone({ area }: { area: AreaMenu | 'plataforma' }) {
  return (
    <svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
      {ICONES[area]}
    </svg>
  );
}

/**
 * Moldura das telas da empresa: menu lateral escuro (design aprovado em 15/12/2026).
 * Todos entram na Caixa; o menu mostra mais itens conforme o papel. A proteção real fica no banco (R-04).
 */
export function Moldura({ empresaId, area, contador, children }: { empresaId: string; area: AreaMenu; contador?: number; children: ReactNode }) {
  const [eu, setEu] = useState<Eu | null>(null);
  const [nomePerfil, setNomePerfil] = useState('');
  const [plataforma, setPlataforma] = useState(false);
  const [variasEmpresas, setVariasEmpresas] = useState(false);
  const avisos = useAvisos(empresaId);
  const tema = useTemaPessoal();

  useEffect(() => {
    try { window.localStorage.setItem('cc-ultima-empresa', empresaId); } catch { /* sem armazenamento */ }
  }, [empresaId]);

  useEffect(() => {
    let ativo = true;
    void supabase.auth.getUser().then(async ({ data }) => {
      const uid = data.user?.id;
      if (!uid) return;
      const [membro, perfil, equipeS7ven, vinculos] = await Promise.all([
        supabase.from('membros').select('id, papel, nome_exibicao').eq('empresa_id', empresaId).eq('usuario_id', uid).eq('ativo', true).maybeSingle(),
        supabase.from('perfis').select('nome, email').eq('id', uid).maybeSingle(),
        supabase.from('plataforma_usuarios').select('usuario_id').eq('usuario_id', uid).maybeSingle(),
        supabase.from('membros').select('empresa_id', { count: 'exact', head: true }).eq('usuario_id', uid).eq('ativo', true),
      ]);
      if (!ativo) return;
      setEu((membro.data as Eu | null) ?? null);
      setNomePerfil(((perfil.data?.nome as string | null) || (perfil.data?.email as string | null) || '').trim());
      setPlataforma(Boolean(equipeS7ven.data));
      setVariasEmpresas((vinculos.count ?? 0) > 1);
    }, () => undefined);
    return () => {
      ativo = false;
    };
  }, [empresaId]);

  const papel = eu?.papel ?? '';
  const gestao = papel === 'admin' || papel === 'gestor';
  const itens: { area: AreaMenu; rotulo: string; para: string; mostrar: boolean }[] = [
    { area: 'caixa', rotulo: 'Caixa', para: `/empresa/${empresaId}/caixa`, mostrar: papel !== 'financeiro' },
    { area: 'respostas', rotulo: 'Respostas rápidas', para: `/empresa/${empresaId}/respostas`, mostrar: papel !== '' },
    { area: 'ensaio', rotulo: 'Ensaio', para: `/empresa/${empresaId}/ensaio`, mostrar: gestao },
    { area: 'equipe', rotulo: 'Equipe', para: `/empresa/${empresaId}/equipe`, mostrar: papel === 'admin' || plataforma },
    { area: 'loja', rotulo: 'Configurações da loja', para: `/empresa/${empresaId}/escalas`, mostrar: papel === 'admin' || plataforma },
  ];
  const nomeVisto = eu?.nome_exibicao?.trim() || nomePerfil;

  return (
    <div className="moldura">
      <nav className="menu-lateral" aria-label="Menu principal">
        <Link to="/" className="menu-marca" aria-label="Chat Closer · início">CC</Link>
        {itens.filter((i) => i.mostrar).map((i) => (
          <Link key={i.area} to={i.para} className={`menu-item ${area === i.area ? 'ativo' : ''}`} aria-label={i.rotulo} title={i.rotulo}
            aria-current={area === i.area ? 'page' : undefined}>
            <Icone area={i.area} />
            {i.area === 'caixa' && (contador ?? 0) > 0 && <span className="menu-contador" aria-label={`${contador} esperando`}>{contador}</span>}
          </Link>
        ))}
        {plataforma && (
          <Link to="/plataforma" className="menu-item" aria-label="Painel S7ven" title="Painel S7ven"><Icone area="plataforma" /></Link>
        )}
        <span className="menu-espaco" />
        <details className="menu-pop">
          <summary className="menu-item" aria-label="Avisos" title="Avisos">
            <svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 20h4" /></svg>
            {!avisos.push && <span className="menu-ponto" aria-hidden="true" />}
          </summary>
          <div className="menu-painel">
            <strong>Avisos</strong>
            <p className="discreto">Com os avisos ativados, você recebe conversa nova mesmo com o app fechado.</p>
            <div className="bloco"><ControlesAvisos avisos={avisos} /></div>
          </div>
        </details>
        <details className="menu-pop">
          <summary className="menu-avatar" aria-label="Meu perfil" title="Meu perfil">{iniciais(nomeVisto) || '?'}</summary>
          <div className="menu-painel">
            <strong>{nomeVisto || 'Meu perfil'}</strong>
            {eu && <NomeQueOClienteVe membroId={eu.id} atual={eu.nome_exibicao} padrao={nomePerfil}
              aoSalvar={(n) => setEu((x) => (x ? { ...x, nome_exibicao: n } : x))} />}
            <SeletorTema {...tema} />
            {variasEmpresas && <Link to="/?escolher=1">Trocar de empresa</Link>}
            <button className="secundario" disabled={avisos.ocupado} onClick={avisos.sair}>Sair</button>
          </div>
        </details>
      </nav>
      <div className="moldura-conteudo">{children}</div>
    </div>
  );
}

function NomeQueOClienteVe({ membroId, atual, padrao, aoSalvar }: { membroId: string; atual: string | null; padrao: string; aoSalvar: (n: string | null) => void }) {
  const [nome, setNome] = useState(atual ?? '');
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  return (
    <form className="bloco" onSubmit={(e) => {
      e.preventDefault();
      setAviso(null);
      void supabase.rpc('definir_nome_exibicao', { p_membro: membroId, p_nome: nome.trim() || null }).then(
        ({ error }) => {
          if (error) return setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
          aoSalvar(nome.trim() || null);
          setAviso({ tipo: 'ok', texto: 'Salvo.' });
        },
        () => setAviso({ tipo: 'erro', texto: 'Não foi possível salvar.' }),
      );
    }}>
      <label>
        Nome que o cliente vê
        <input value={nome} onChange={(e) => setNome(e.target.value)} placeholder={padrao || 'Seu nome'} maxLength={60} />
      </label>
      <button type="submit" className="secundario">Salvar nome</button>
      {aviso && <span role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</span>}
    </form>
  );
}
