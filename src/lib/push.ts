import { supabase } from './supabase';
import { pedirPermissao } from './notificacoes';

const runtime = (globalThis as { __CONFIG__?: { vapidPublicKey?: string } }).__CONFIG__;
const chave = runtime?.vapidPublicKey || (import.meta.env.VITE_VAPID_PUBLIC_KEY as string | undefined);
export const pushDisponivel = () => Boolean(chave && 'serviceWorker' in navigator && 'PushManager' in window);
export function aparelhoId(): string {
  const salvo = localStorage.getItem('cc-aparelho');
  if (salvo) return salvo;
  const id = crypto.randomUUID();
  localStorage.setItem('cc-aparelho', id);
  return id;
}
export async function registrarWorker() {
  if ('serviceWorker' in navigator) return navigator.serviceWorker.register('/sw.js', { scope: '/', updateViaCache: 'none' });
}
export async function ativarPush(empresaId: string) {
  if (!pushDisponivel()) throw new Error('Os avisos com o app fechado ainda não estão configurados neste navegador.');
  if (await pedirPermissao() !== 'granted') throw new Error('Libere os avisos nas permissões do navegador.');
  await registrarWorker();
  const worker = await navigator.serviceWorker.ready;
  const publica = Uint8Array.from(atob(chave!.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
  let inscricao = await worker.pushManager.getSubscription();
  const atual = inscricao?.options.applicationServerKey;
  if (atual && String(new Uint8Array(atual)) !== String(publica)) {
    await inscricao!.unsubscribe(); inscricao = null;
  }
  inscricao ??= await worker.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: publica });
  const json = inscricao.toJSON();
  const { error } = await supabase.rpc('push_inscrever', { p_empresa: empresaId, p_aparelho: aparelhoId(),
    p_endpoint: inscricao.endpoint, p_p256dh: json.keys?.p256dh, p_auth: json.keys?.auth });
  if (error) throw new Error('Não foi possível ativar os avisos. Tente novamente.');
  const { data: sessao } = await supabase.auth.getUser();
  if (!sessao.user) throw new Error('Faça login novamente para ativar os avisos.');
  localStorage.setItem('cc-push-ativo', 'sim');
  localStorage.setItem('cc-push-empresa', empresaId);
  localStorage.setItem('cc-push-usuario', sessao.user.id);
  worker.active?.postMessage({ tipo: 'push-ativo', ativo: true, usuario: sessao.user.id });
}
/** Renova o cadastro ao reabrir o app, sem pedir permissão fora de um clique. */
export async function restaurarPush(usuarioId: string): Promise<boolean> {
  if (!pushAtivo()) return false;
  if (localStorage.getItem('cc-push-usuario') !== usuarioId || Notification.permission !== 'granted') {
    await desativarPush();
    return false;
  }
  const empresa = localStorage.getItem('cc-push-empresa');
  const worker = await navigator.serviceWorker.getRegistration();
  if (!empresa || !await worker?.pushManager.getSubscription()) {
    await desativarPush();
    return false;
  }
  await ativarPush(empresa);
  return true;
}
export async function desativarPush() {
  localStorage.removeItem('cc-push-ativo');
  const worker = await navigator.serviceWorker?.getRegistration();
  worker?.active?.postMessage({ tipo: 'push-ativo', ativo: false });
  await (await worker?.pushManager.getSubscription())?.unsubscribe();
  const { error } = await supabase.rpc('push_desinscrever', { p_aparelho: aparelhoId() });
  if (error) throw new Error('Avisos desativados no navegador. A remoção no servidor ficou pendente.');
}
export function pushAtivo() {
  try { return localStorage.getItem('cc-push-ativo') === 'sim'; } catch { return false; }
}
export function acompanharFoco() {
  const sinal = () => {
    if (!pushAtivo()) return;
    void supabase.rpc('push_foco', { p_aparelho: aparelhoId(), p_foco: !document.hidden && document.hasFocus() }).then(() => undefined, () => undefined);
  };
  sinal();
  const timer = window.setInterval(sinal, 20000);
  window.addEventListener('focus', sinal); window.addEventListener('blur', sinal); document.addEventListener('visibilitychange', sinal);
  return () => {
    clearInterval(timer); window.removeEventListener('focus', sinal); window.removeEventListener('blur', sinal); document.removeEventListener('visibilitychange', sinal);
  };
}
