import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import { formatarTelefone, nomeDoContato } from '../lib/caixa';
import { iniciais } from '../lib/notificacoes';
import { mensagemDeErro } from '../lib/texto';
import { REDES, ehRede } from './IconeRede';

type Contato = { id: string; nome: string | null; nome_whatsapp: string | null; telefone: string | null; criado_em: string; dono_membro_id: string | null };
type Anterior = { id: string; responsavel_id: string | null; vendedor_anterior_id: string | null; finalizado_em: string | null; chegou_em: string };

/** Painel do contato à direita da conversa: dados, carteira, compras (P5) e atendimentos anteriores. */
export function PainelContato({ conversaId, rede, equipe, fuso, aoFechar }: {
  conversaId: string; rede: string; equipe: { id: string; nome: string }[]; fuso: string; aoFechar?: () => void;
}) {
  const [contato, setContato] = useState<Contato | null>(null);
  const [anteriores, setAnteriores] = useState<Anterior[]>([]);
  const [editando, setEditando] = useState(false);
  const [nome, setNome] = useState('');
  const [aviso, setAviso] = useState<string | null>(null);
  const [versao, setVersao] = useState(0);

  useEffect(() => {
    let ativo = true;
    void (async () => {
      const conversa = await supabase.from('conversas').select('contato_id').eq('id', conversaId).maybeSingle();
      const contatoId = conversa.data?.contato_id as string | undefined;
      if (!contatoId) return;
      const [c, a] = await Promise.all([
        supabase.from('contatos').select('id, nome, nome_whatsapp, telefone, criado_em, dono_membro_id').eq('id', contatoId).maybeSingle(),
        supabase.from('atendimentos').select('id, responsavel_id, vendedor_anterior_id, finalizado_em, chegou_em')
          .eq('conversa_id', conversaId).eq('status', 'finalizado').order('chegou_em', { ascending: false }).limit(5),
      ]);
      if (!ativo) return;
      setContato((c.data as Contato | null) ?? null);
      setNome((c.data?.nome as string | null) ?? '');
      setAnteriores((a.data ?? []) as Anterior[]);
    })().catch(() => undefined);
    return () => {
      ativo = false;
    };
  }, [conversaId, versao]);

  if (!contato) return <aside className="painel-contato" aria-label="Contato"><p className="discreto">Carregando contato…</p></aside>;
  const nomeDe = (id: string | null) => equipe.find((m) => m.id === id)?.nome ?? '—';
  const dataCurta = (iso: string | null) => (iso
    ? new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, day: '2-digit', month: '2-digit', year: '2-digit' }).format(new Date(iso)) : '');
  const desde = new Intl.DateTimeFormat('pt-BR', { timeZone: fuso, month: '2-digit', year: 'numeric' }).format(new Date(contato.criado_em));
  const titulo = nomeDoContato(contato);

  return (
    <aside className="painel-contato" aria-label="Contato">
      {aoFechar && <button className="link fechar-painel" onClick={aoFechar}>Fechar ✕</button>}
      <div className="contato-cabecalho">
        <span className="avatar grande" aria-hidden="true">{iniciais(titulo)}</span>
        <div>
          <strong className="contato-nome">{titulo}</strong>
          <div className="discreto">{formatarTelefone(contato.telefone)}</div>
        </div>
      </div>

      {editando ? (
        <form className="bloco" onSubmit={(e) => {
          e.preventDefault();
          setAviso(null);
          void supabase.rpc('editar_contato', { p_contato: contato.id, p_nome: nome.trim() || null }).then(
            ({ error }) => {
              if (error) return setAviso(mensagemDeErro(error));
              setEditando(false);
              setVersao((v) => v + 1);
            },
            () => setAviso('Não foi possível salvar.'),
          );
        }}>
          <label>Nome do contato<input value={nome} onChange={(e) => setNome(e.target.value)} placeholder={contato.nome_whatsapp ?? 'Nome'} maxLength={120} /></label>
          <span className="linha">
            <button type="submit">Salvar</button>
            <button type="button" className="secundario" onClick={() => { setEditando(false); setNome(contato.nome ?? ''); }}>Cancelar</button>
          </span>
          {aviso && <span role="alert" className="erro">{aviso}</span>}
        </form>
      ) : (
        <dl className="dados-contato">
          <div><dt>Carteira</dt><dd>{contato.dono_membro_id ? nomeDe(contato.dono_membro_id) : 'Sem carteira'}</dd></div>
          <div><dt>Canal</dt><dd>{REDES[ehRede(rede) ? rede : 'whatsapp'].nome}</dd></div>
          {contato.nome_whatsapp && contato.nome && contato.nome !== contato.nome_whatsapp && <div><dt>No WhatsApp</dt><dd>{contato.nome_whatsapp}</dd></div>}
          <div><dt>Cliente desde</dt><dd>{desde}</dd></div>
          <button className="secundario pequeno" onClick={() => setEditando(true)}>Editar contato</button>
        </dl>
      )}

      <section>
        <h3 className="rotulo-secao">Compras</h3>
        <div className="numeros">
          <div><span>Compras</span><strong>—</strong></div>
          <div><span>Ticket médio</span><strong>—</strong></div>
        </div>
        <p className="discreto">Aparece quando os atendimentos forem finalizados com o que foi vendido.</p>
      </section>

      <section>
        <h3 className="rotulo-secao">Atendimentos anteriores</h3>
        {anteriores.length === 0 && <p className="discreto">Primeiro atendimento por aqui.</p>}
        <ul className="anteriores">
          {anteriores.map((a) => (
            <li key={a.id}>
              <span>com {nomeDe(a.responsavel_id ?? a.vendedor_anterior_id)}</span>
              <span className="discreto">{dataCurta(a.finalizado_em ?? a.chegou_em)}</span>
            </li>
          ))}
        </ul>
      </section>
    </aside>
  );
}
