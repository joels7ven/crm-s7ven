import { supabase } from './supabase';
import type { Papel } from './papeis';

export type ResultadoConvite =
  | { ok: true; jaTemConta: boolean }
  | { ok: false; erro: string };

/** Chama a edge function enviar-convite (registra o convite no banco e manda o e-mail). */
export async function enviarConvite(empresaId: string, email: string, papel: Papel): Promise<ResultadoConvite> {
  const { data, error } = await supabase.functions.invoke('enviar-convite', {
    body: { empresa_id: empresaId, email: email.trim().toLowerCase(), papel },
  });
  if (error) {
    let mensagem = 'Não foi possível enviar o convite.';
    const contexto = (error as { context?: Response }).context;
    if (contexto && typeof contexto.json === 'function') {
      const corpo = (await contexto.json().catch(() => null)) as { erro?: string } | null;
      if (corpo?.erro) mensagem = corpo.erro;
    }
    return { ok: false, erro: mensagem };
  }
  const corpo = (data ?? {}) as { ok?: boolean; ja_tem_conta?: boolean; erro?: string };
  if (!corpo.ok) return { ok: false, erro: corpo.erro ?? 'Não foi possível enviar o convite.' };
  return { ok: true, jaTemConta: Boolean(corpo.ja_tem_conta) };
}

/** Liga os convites pendentes do e-mail logado às empresas. Falha silenciosa: o login segue normal. */
export async function aceitarConvitesPendentes(): Promise<number> {
  const { data, error } = await supabase.rpc('aceitar_convites');
  if (error) return 0;
  return typeof data === 'number' ? data : 0;
}
