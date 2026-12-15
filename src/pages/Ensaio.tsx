import { useParams } from 'react-router-dom';
import { EnsaioCliente } from './Atendimento';
import { Moldura } from './Moldura';

/** Ensaio (gestão): clientes simulados, um a um ou em massa, entram na distribuição de verdade. */
export function Ensaio() {
  const { empresaId = '' } = useParams();
  return (
    <Moldura empresaId={empresaId} area="ensaio">
      <div className="pagina">
        <h1>Ensaio</h1>
        <p className="discreto">Use para treinar a equipe. As conversas simuladas aparecem na Caixa como se fossem de clientes, mas nada sai para o WhatsApp.</p>
        <EnsaioCliente empresaId={empresaId} aberto />
        <p className="discreto">Esta empresa não tem canal de ensaio? Então nada aparece acima: o ensaio fica na loja de treino.</p>
      </div>
    </Moldura>
  );
}
