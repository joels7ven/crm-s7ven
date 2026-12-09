import { useEffect, useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { gerarSlug, mensagemDeErro } from '../lib/texto';
import { CanaisEmpresa } from './CanaisEmpresa';
import { ConviteForm } from './ConviteForm';
import { Topo } from './Topo';

type Empresa = { id: string; nome: string; slug: string; fuso: string; ativa: boolean; criado_em: string };

/** Console S7ven mínimo (P0): lista de empresas, criar empresa e convidar o primeiro admin. */
export function Plataforma() {
  const [empresas, setEmpresas] = useState<Empresa[]>([]);
  const [nome, setNome] = useState('');
  const [fuso, setFuso] = useState('America/Cuiaba');
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  const [salvando, setSalvando] = useState(false);
  const [aberta, setAberta] = useState<string | null>(null);
  const [canaisDe, setCanaisDe] = useState<string | null>(null);

  const [versao, setVersao] = useState(0);
  const recarregar = () => setVersao((v) => v + 1);

  useEffect(() => {
    let ativo = true;
    async function buscar() {
      const { data, error } = await supabase.from('empresas').select('id, nome, slug, fuso, ativa, criado_em').order('criado_em');
      if (!ativo) return;
      if (error) setAviso({ tipo: 'erro', texto: 'Não foi possível carregar as empresas.' });
      else setEmpresas((data ?? []) as Empresa[]);
    }
    void buscar();
    return () => {
      ativo = false;
    };
  }, [versao]);

  async function criar(evento: FormEvent) {
    evento.preventDefault();
    setAviso(null);
    const slug = gerarSlug(nome);
    if (!slug) return setAviso({ tipo: 'erro', texto: 'Informe o nome da empresa.' });
    setSalvando(true);
    try {
      const { data, error } = await supabase.rpc('plataforma_criar_empresa', { p_nome: nome, p_slug: slug, p_fuso: fuso });
      if (error) setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
      else {
        setAviso({ tipo: 'ok', texto: `Empresa criada. Agora convide o administrador dela.` });
        setNome('');
        setAberta(typeof data === 'string' ? data : null);
        recarregar();
      }
    } finally {
      setSalvando(false);
    }
  }

  return (
    <main className="pagina">
      <Topo voltar />
      <h1>Painel S7ven</h1>
      <section className="cartao largo">
        <h2>Nova empresa</h2>
        <form className="linha-form" onSubmit={criar} aria-label="Criar empresa">
          <input placeholder="Nome da empresa" aria-label="Nome da empresa" required value={nome} onChange={(e) => setNome(e.target.value)} />
          <select aria-label="Fuso horário" value={fuso} onChange={(e) => setFuso(e.target.value)}>
            <option value="America/Cuiaba">Cuiabá (MT/MS)</option>
            <option value="America/Sao_Paulo">Brasília (SP/RJ/MG…)</option>
            <option value="America/Manaus">Manaus (AM)</option>
            <option value="America/Porto_Velho">Porto Velho (RO)</option>
          </select>
          <button type="submit" disabled={salvando}>{salvando ? 'Criando…' : 'Criar'}</button>
        </form>
        {nome && <p className="discreto">Identificador: {gerarSlug(nome) || '—'}</p>}
        {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}
      </section>

      <h2>Empresas ({empresas.length})</h2>
      <ul className="lista">
        {empresas.map((e) => (
          <li key={e.id} className="bloco">
            <div className="linha">
              <strong>{e.nome}</strong>
              <span className="etiqueta">{e.ativa ? 'Ativa' : 'Desativada'}</span>
              <span className="discreto">{e.fuso}</span>
              <button className="secundario" onClick={() => setAberta(aberta === e.id ? null : e.id)}>
                {aberta === e.id ? 'Fechar' : 'Convidar'}
              </button>
              <button className="secundario" onClick={() => setCanaisDe(canaisDe === e.id ? null : e.id)}>
                {canaisDe === e.id ? 'Fechar canais' : 'Canais'}
              </button>
              <Link to={`/empresa/${e.id}/equipe`}>Equipe</Link>
            </div>
            {aberta === e.id && <ConviteForm empresaId={e.id} papelInicial="admin" />}
            {canaisDe === e.id && <CanaisEmpresa empresaId={e.id} fuso={e.fuso} />}
          </li>
        ))}
      </ul>
    </main>
  );
}
