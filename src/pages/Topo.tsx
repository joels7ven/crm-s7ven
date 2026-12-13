import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { ROTULO_TEMA, TEMAS, definirTemaPessoal, ehTema, temaPessoalAtual } from '../lib/tema';
import { definirSom, pedirPermissao, permissaoSistema, somLigado } from '../lib/notificacoes';

export function Topo({ voltar }: { voltar?: boolean }) {
  const [tema, setTema] = useState<string>(temaPessoalAtual() ?? '');
  const [permissao, setPermissao] = useState(permissaoSistema());
  const [som, setSom] = useState(somLigado());

  // O tema pessoal fica no perfil (vale em qualquer aparelho).
  useEffect(() => {
    let ativo = true;
    void supabase.auth.getUser().then(async ({ data }) => {
      if (!data.user) return;
      const { data: perfil } = await supabase.from('perfis').select('tema').eq('id', data.user.id).maybeSingle();
      if (!ativo) return;
      const t = (perfil?.tema as string | null) ?? null;
      definirTemaPessoal(t);
      setTema(t ?? '');
    }, () => undefined);
    return () => {
      ativo = false;
    };
  }, []);

  function trocar(valor: string) {
    setTema(valor);
    definirTemaPessoal(valor || null);
    void supabase.rpc('definir_meu_tema', { p_tema: ehTema(valor) ? valor : null }).then(() => undefined, () => undefined);
  }

  return (
    <header className="topo">
      <span className="marca">Chat Closer</span>
      <nav className="acoes">
        {voltar && <Link to="/">Início</Link>}
        <label>
          <span className="sr">Tema</span>
          <select value={tema} onChange={(e) => trocar(e.target.value)} aria-label="Tema do aplicativo">
            <option value="">Tema da empresa</option>
            {TEMAS.map((t) => <option key={t} value={t}>{ROTULO_TEMA[t]}</option>)}
          </select>
        </label>
        {permissao === 'default' ? (
          <button className="secundario botao-sino" onClick={() => void pedirPermissao().then(setPermissao)}
            title="Mostrar avisos do Chat Closer no canto da tela, mesmo com outra janela aberta">🔔 Ativar avisos</button>
        ) : (
          <button className="secundario botao-sino" aria-pressed={som}
            title={permissao === 'denied' ? 'Avisos do sistema bloqueados no navegador (libere no cadeado da barra de endereço). O som e os cartões no app continuam.' : 'Ligar ou desligar o som dos avisos'}
            onClick={() => {
              definirSom(!som);
              setSom(!som);
            }}>{som ? '🔔 Som ligado' : '🔕 Som desligado'}</button>
        )}
        <button className="secundario" onClick={() => void supabase.auth.signOut()}>Sair</button>
      </nav>
    </header>
  );
}
