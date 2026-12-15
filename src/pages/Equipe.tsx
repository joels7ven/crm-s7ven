import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { PAPEIS, ROTULO_PAPEL, ehPapel, type Papel } from '../lib/papeis';
import { mensagemDeErro } from '../lib/texto';
import { ConviteForm } from './ConviteForm';
import { Moldura } from './Moldura';

type Membro = { id: string; usuario_id: string; papel: string; ativo: boolean; nome_exibicao: string | null; perfis: { nome: string | null; email: string | null } | null };
type Convite = { id: string; email: string; papel: string; status: string; criado_em: string };

/** Equipe da empresa (admin e plataforma): papéis, ativar/desativar e convites. As regras valem no banco (R-04). */
export function Equipe() {
  const { empresaId = '' } = useParams();
  const [nomeEmpresa, setNomeEmpresa] = useState('');
  const [membros, setMembros] = useState<Membro[]>([]);
  const [convites, setConvites] = useState<Convite[]>([]);
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);

  const [versao, setVersao] = useState(0);
  const carregar = () => setVersao((v) => v + 1);

  useEffect(() => {
    let ativo = true;
    async function buscar() {
      const [empresa, lista, pendentes] = await Promise.all([
        supabase.from('empresas').select('nome').eq('id', empresaId).maybeSingle(),
        supabase.from('membros').select('id, usuario_id, papel, ativo, nome_exibicao').eq('empresa_id', empresaId).order('criado_em'),
        supabase.from('convites').select('id, email, papel, status, criado_em').eq('empresa_id', empresaId).eq('status', 'pendente').order('criado_em'),
      ]);
      if (!ativo) return;
      setNomeEmpresa(empresa.data?.nome ?? '');
      if (lista.error) return setAviso({ tipo: 'erro', texto: 'Não foi possível carregar a equipe.' });
      const ids = (lista.data ?? []).map((m) => m.usuario_id);
      const perfis = ids.length
        ? await supabase.from('perfis').select('id, nome, email').in('id', ids)
        : { data: [] as { id: string; nome: string | null; email: string | null }[] };
      if (!ativo) return;
      const porId = new Map((perfis.data ?? []).map((p) => [p.id, p]));
      setMembros((lista.data ?? []).map((m) => ({ ...m, perfis: porId.get(m.usuario_id) ?? null })));
      setConvites((pendentes.data ?? []) as Convite[]);
    }
    void buscar();
    return () => {
      ativo = false;
    };
  }, [empresaId, versao]);

  async function executar(promessa: PromiseLike<{ error: unknown }>, ok: string) {
    setAviso(null);
    const { error } = await promessa;
    if (error) setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
    else setAviso({ tipo: 'ok', texto: ok });
    carregar();
  }

  const trocarPapel = (m: Membro, papel: Papel) =>
    executar(supabase.rpc('alterar_papel_membro', { p_membro: m.id, p_papel: papel }), 'Papel atualizado.');
  const alternarAtivo = (m: Membro) =>
    executar(supabase.rpc('definir_membro_ativo', { p_membro: m.id, p_ativo: !m.ativo }), m.ativo ? 'Acesso desativado.' : 'Acesso reativado.');
  const cancelar = (c: Convite) =>
    executar(supabase.rpc('cancelar_convite', { p_convite: c.id }), 'Convite cancelado.');

  const nomearCliente = (m: Membro) => {
    const novo = window.prompt('Nome que o cliente vê no topo das mensagens (vazio = nome do perfil):', m.nome_exibicao ?? m.perfis?.nome ?? '');
    if (novo === null) return;
    void executar(supabase.rpc('definir_nome_exibicao', { p_membro: m.id, p_nome: novo.trim() || null }), 'Nome atualizado.');
  };

  return (
    <Moldura empresaId={empresaId} area="equipe">
    <main className="pagina">
      <h1>Equipe {nomeEmpresa && `· ${nomeEmpresa}`}</h1>
      {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}

      <section className="cartao largo">
        <h2>Convidar pessoa</h2>
        <ConviteForm empresaId={empresaId} aoEnviar={() => void carregar()} />
      </section>

      <h2>Pessoas ({membros.length})</h2>
      <ul className="lista">
        {membros.map((m) => (
          <li key={m.id} className="linha">
            <strong>{m.perfis?.nome || m.perfis?.email || 'Usuário'}</strong>
            <span className="discreto">{m.perfis?.email}</span>
            <button className="link" title="Nome que aparece no topo das mensagens para o cliente" onClick={() => nomearCliente(m)}>
              Cliente vê: {m.nome_exibicao || m.perfis?.nome || '—'}
            </button>
            <select aria-label="Papel" value={m.papel} onChange={(e) => ehPapel(e.target.value) && void trocarPapel(m, e.target.value)}>
              {PAPEIS.map((p) => <option key={p} value={p}>{ROTULO_PAPEL[p]}</option>)}
            </select>
            <span className="etiqueta">{m.ativo ? 'Ativo' : 'Desativado'}</span>
            <button className="secundario" onClick={() => void alternarAtivo(m)}>{m.ativo ? 'Desativar' : 'Reativar'}</button>
          </li>
        ))}
      </ul>

      {convites.length > 0 && (
        <>
          <h2>Convites pendentes ({convites.length})</h2>
          <ul className="lista">
            {convites.map((c) => (
              <li key={c.id} className="linha">
                <span>{c.email}</span>
                <span className="etiqueta">{ehPapel(c.papel) ? ROTULO_PAPEL[c.papel] : c.papel}</span>
                <button className="secundario" onClick={() => void cancelar(c)}>Cancelar</button>
              </li>
            ))}
          </ul>
        </>
      )}
    </main>
    </Moldura>
  );
}
