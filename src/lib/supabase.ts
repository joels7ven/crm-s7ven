import { createClient } from '@supabase/supabase-js';

type ConfigRuntime = { supabaseUrl?: string; supabaseKey?: string };
const runtime: ConfigRuntime = (globalThis as { __CONFIG__?: ConfigRuntime }).__CONFIG__ ?? {};

// Ordem: config.js gerado na subida do container → variáveis VITE_ do build/dev.
const url = runtime.supabaseUrl || (import.meta.env.VITE_SUPABASE_URL as string | undefined) || '';
const chave = runtime.supabaseKey || (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined) || '';

export const configuracaoOk = Boolean(url && chave);
/** Endereço do projeto Supabase (usado para montar a URL do webhook do canal). */
export const supabaseUrl = url;

// Só a chave publicável vai para o navegador. A chave secreta nunca entra no frontend (R-70).
// Sem configuração, o cliente nasce com valores de preenchimento para o app mostrar o aviso em vez de quebrar.
export const supabase = createClient(configuracaoOk ? url : 'http://localhost', configuracaoOk ? chave : 'chave-ausente', {
  auth: { persistSession: true, autoRefreshToken: true },
});
