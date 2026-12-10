/** Gera o identificador da empresa (slug) a partir do nome: "EP Agropecuária" → "ep-agropecuaria". */
export function gerarSlug(nome: string): string {
  return nome
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 60)
    .replace(/-+$/g, '');
}

export function emailValido(email: string): boolean {
  return /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email.trim());
}

/** Mensagem amigável para erros vindos do banco ou da edge function. */
export function mensagemDeErro(erro: unknown, padrao = 'Não foi possível concluir. Tente de novo.'): string {
  if (!erro || typeof erro !== 'object') return padrao;
  const { code, message } = erro as { code?: string; message?: string };
  if (code === '42501') return message && !/permission denied/i.test(message) ? message : 'Você não tem permissão para isso.';
  if (code === '23505') return message?.includes('duplicate key') ? 'Já existe um cadastro com esses dados.' : (message ?? padrao);
  if (code === 'P0001' || code === '22023' || code === '40001') return message ?? padrao;
  return padrao;
}
