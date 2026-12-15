import { useEffect, useState } from 'react';
import { useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { mensagemDeErro } from '../lib/texto';
import type { RespostaRapida } from '../lib/caixa';
import { Moldura } from './Moldura';

/** Respostas rápidas da empresa: a gestão cadastra; todos usam na Caixa digitando /atalho. */
export function RespostasRapidas() {
  const { empresaId = '' } = useParams();
  const [lista, setLista] = useState<RespostaRapida[]>([]);
  const [gestao, setGestao] = useState(false);
  const [editando, setEditando] = useState<RespostaRapida | null>(null);
  const [atalho, setAtalho] = useState('');
  const [texto, setTexto] = useState('');
  const [aviso, setAviso] = useState<{ tipo: 'ok' | 'erro'; texto: string } | null>(null);
  const [versao, setVersao] = useState(0);

  useEffect(() => {
    let ativo = true;
    void (async () => {
      const { data: usuario } = await supabase.auth.getUser();
      const [r, m] = await Promise.all([
        supabase.from('respostas_rapidas').select('id, atalho, texto').eq('empresa_id', empresaId).order('atalho'),
        supabase.from('membros').select('papel').eq('empresa_id', empresaId).eq('usuario_id', usuario.user?.id ?? '').eq('ativo', true).maybeSingle(),
      ]);
      if (!ativo) return;
      setLista((r.data ?? []) as RespostaRapida[]);
      setGestao(m.data?.papel === 'admin' || m.data?.papel === 'gestor');
    })().catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [empresaId, versao]);

  function limpar() {
    setEditando(null);
    setAtalho('');
    setTexto('');
  }

  async function salvar() {
    setAviso(null);
    const { error } = await supabase.rpc('salvar_resposta_rapida', {
      p_empresa: empresaId, p_id: editando?.id ?? null, p_atalho: atalho, p_texto: texto,
    });
    if (error) return setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
    setAviso({ tipo: 'ok', texto: editando ? 'Resposta atualizada.' : 'Resposta criada.' });
    limpar();
    setVersao((v) => v + 1);
  }

  async function remover(r: RespostaRapida) {
    setAviso(null);
    const { error } = await supabase.rpc('remover_resposta_rapida', { p_id: r.id });
    if (error) return setAviso({ tipo: 'erro', texto: mensagemDeErro(error) });
    setAviso({ tipo: 'ok', texto: `/${r.atalho} removida.` });
    if (editando?.id === r.id) limpar();
    setVersao((v) => v + 1);
  }

  return (
    <Moldura empresaId={empresaId} area="respostas">
      <div className="pagina">
        <h1>Respostas rápidas</h1>
        <p className="discreto">Na Caixa, digite <code>/</code> e o começo do atalho, ou clique no atalho acima da caixa de texto. <code>{'{{nome}}'}</code> vira o primeiro nome do cliente.</p>
        {aviso && <p role={aviso.tipo === 'erro' ? 'alert' : 'status'} className={aviso.tipo === 'erro' ? 'erro' : 'sucesso'}>{aviso.texto}</p>}
        {gestao && (
          <form className="cartao-largo bloco" onSubmit={(e) => { e.preventDefault(); void salvar(); }}>
            <h2>{editando ? `Editar /${editando.atalho}` : 'Nova resposta'}</h2>
            <label>
              Atalho
              <input value={atalho} onChange={(e) => setAtalho(e.target.value.toLowerCase().replace(/\s+/g, '-'))} placeholder="entrega-hoje" maxLength={31} />
            </label>
            <label>
              Texto
              <textarea rows={3} value={texto} onChange={(e) => setTexto(e.target.value)} maxLength={1000}
                placeholder="Oi {{nome}}! Entregamos hoje na cidade para pedidos feitos até as 15h." />
            </label>
            <span className="linha">
              <button type="submit" disabled={!atalho.trim() || !texto.trim()}>{editando ? 'Salvar' : 'Criar resposta'}</button>
              {editando && <button type="button" className="secundario" onClick={limpar}>Cancelar</button>}
            </span>
          </form>
        )}
        {lista.length === 0 && <p className="discreto">{gestao ? 'Nenhuma resposta ainda. Crie a primeira acima.' : 'A gestão ainda não cadastrou respostas rápidas.'}</p>}
        <ul className="lista">
          {lista.map((r) => (
            <li key={r.id} className="resposta-item">
              <strong>/{r.atalho}</strong>
              <span className="resposta-texto">{r.texto}</span>
              {gestao && (
                <span className="linha">
                  <button className="link" onClick={() => { setEditando(r); setAtalho(r.atalho); setTexto(r.texto); }}>Editar</button>
                  <button className="link" onClick={() => void remover(r)}>Remover</button>
                </span>
              )}
            </li>
          ))}
        </ul>
      </div>
    </Moldura>
  );
}
