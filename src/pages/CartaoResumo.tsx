import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';

type Resumo = { assunto?: string; produto?: string; quantidade?: string; cidade?: string; urgencia?: string; observacao?: string; origem?: string };

const ROTULOS: [keyof Resumo, string][] = [
  ['assunto', 'Assunto'],
  ['produto', 'Produto'],
  ['quantidade', 'Quantidade'],
  ['cidade', 'Cidade'],
  ['urgencia', 'Urgência'],
  ['observacao', 'Observação'],
];

/** Cartão-resumo que a IA preencheu ao encaminhar (P4). Aparece no topo da conversa para o vendedor. */
export function CartaoResumo({ atendimentoId }: { atendimentoId: string | null }) {
  const [resumo, setResumo] = useState<Resumo | null>(null);

  useEffect(() => {
    let ativo = true;
    if (!atendimentoId) return;
    supabase.from('atendimentos').select('resumo').eq('id', atendimentoId).maybeSingle().then(
      ({ data }) => {
        if (ativo) setResumo((data?.resumo as Resumo | null) ?? null);
      },
      () => undefined,
    );
    return () => {
      ativo = false;
    };
  }, [atendimentoId]);

  const itens = ROTULOS.filter(([k]) => resumo?.[k]);
  if (!atendimentoId || !resumo || itens.length === 0) return null;
  return (
    <section className="cartao-resumo" aria-label="Resumo da IA">
      <span className="cartao-resumo-titulo">{resumo.origem === 'ia' ? '✨ Resumo da IA' : 'Resumo'}</span>
      <dl>
        {itens.map(([k, rotulo]) => (
          <div key={k}>
            <dt>{rotulo}</dt>
            <dd>{resumo[k]}</dd>
          </div>
        ))}
      </dl>
    </section>
  );
}
