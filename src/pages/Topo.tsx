import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { supabase } from '../lib/supabase';
import { ROTULO_TEMA, TEMAS, definirTemaPessoal, ehTema, temaPessoalAtual } from '../lib/tema';
import { definirSom, permissaoSistema, somLigado } from '../lib/notificacoes';
import { acompanharFoco, ativarPush, desativarPush, pushAtivo, restaurarPush } from '../lib/push';

/** Avisos com o app fechado (push), som e sair. Usado no topo simples e no menu lateral. */
export function useAvisos(empresaId?: string) {
  const [permissao, setPermissao] = useState(permissaoSistema());
  const [som, setSom] = useState(somLigado());
  const [push, setPush] = useState(pushAtivo);
  const [ocupado, setOcupado] = useState(false);
  const [erroPush, setErroPush] = useState('');
  useEffect(acompanharFoco, []);

  useEffect(() => {
    let ativo = true;
    void supabase.auth.getUser().then(async ({ data }) => {
      if (!data.user) return;
      try {
        const restaurado = await restaurarPush(data.user.id);
        if (ativo) setPush(restaurado);
      } catch {
        if (ativo) { setPush(pushAtivo()); setErroPush('Não foi possível conferir os avisos deste aparelho.'); }
      }
    }, () => undefined);
    return () => {
      ativo = false;
    };
  }, []);

  async function mudarPush(desativar = false, sair = false) {
    setOcupado(true); setErroPush('');
    try {
      if (desativar || sair) {
        try { if (pushAtivo()) await desativarPush(); }
        finally {
          setPush(false);
          if (sair) await supabase.auth.signOut();
        }
      } else {
        let empresa = empresaId;
        if (!empresa) {
          const { data: usuario } = await supabase.auth.getUser();
          const { data } = await supabase.from('membros').select('empresa_id').eq('usuario_id', usuario.user?.id ?? '')
            .eq('ativo', true).in('papel', ['admin', 'gestor', 'vendedor']).limit(1).maybeSingle();
          empresa = data?.empresa_id as string | undefined;
        }
        if (!empresa) throw new Error('Abra a empresa para ativar os avisos.');
        await ativarPush(empresa); setPush(true); setPermissao(permissaoSistema());
      }
    } catch (erro) { setErroPush(erro instanceof Error ? erro.message : 'Não foi possível atualizar os avisos.'); }
    finally { setOcupado(false); }
  }

  return {
    permissao, som, push, ocupado, erroPush,
    ativar: () => void mudarPush(),
    desativar: () => void mudarPush(true),
    sair: () => void mudarPush(false, true),
    alternarSom: () => { definirSom(!som); setSom(!som); },
  };
}

/** Tema pessoal: fica no perfil e vale em qualquer aparelho. */
export function useTemaPessoal() {
  const [tema, setTema] = useState<string>(temaPessoalAtual() ?? '');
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
  return { tema, trocar };
}

export function SeletorTema({ tema, trocar }: { tema: string; trocar: (v: string) => void }) {
  return (
    <label>
      <span className="sr">Tema</span>
      <select value={tema} onChange={(e) => trocar(e.target.value)} aria-label="Tema do aplicativo">
        <option value="">Tema da empresa</option>
        {TEMAS.map((t) => <option key={t} value={t}>{ROTULO_TEMA[t]}</option>)}
      </select>
    </label>
  );
}

/** Botões de avisos (ativar/desativar neste aparelho e som). */
export function ControlesAvisos({ avisos }: { avisos: ReturnType<typeof useAvisos> }) {
  const { permissao, som, push, ocupado, erroPush } = avisos;
  return (
    <>
      {!push && <button className="secundario botao-sino" disabled={ocupado} onClick={avisos.ativar}
        title="Receber avisos também com o app fechado">🔔 Ativar avisos</button>}
      {push && <button className="secundario" disabled={ocupado} onClick={avisos.desativar}>Desativar avisos neste aparelho</button>}
      {permissao !== 'default' && (
        <button className="secundario botao-sino" aria-pressed={som}
          title={permissao === 'denied' ? 'Avisos do sistema bloqueados no navegador (libere no cadeado da barra de endereço). O som e os cartões no app continuam.' : 'Ligar ou desligar o som dos avisos'}
          onClick={avisos.alternarSom}>{som ? '🔔 Som ligado' : '🔕 Som desligado'}</button>
      )}
      {erroPush && <span role="alert" className="erro">{erroPush}</span>}
    </>
  );
}

/** Topo simples (início e painel S7ven). As telas da empresa usam o menu lateral (Moldura). */
export function Topo({ voltar }: { voltar?: boolean }) {
  const { empresaId } = useParams();
  const avisos = useAvisos(empresaId);
  const tema = useTemaPessoal();
  return (
    <header className="topo">
      <span className="marca"><span className="logo-clozr" role="img" aria-label="Clozr" style={{ height: 26 }} /></span>
      <nav className="acoes">
        {voltar && <Link to="/">Início</Link>}
        <SeletorTema {...tema} />
        <ControlesAvisos avisos={avisos} />
        <button className="secundario" disabled={avisos.ocupado} onClick={avisos.sair}>Sair</button>
      </nav>
    </header>
  );
}
