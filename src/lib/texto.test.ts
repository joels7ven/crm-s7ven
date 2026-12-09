import { describe, expect, it } from 'vitest';
import { emailValido, gerarSlug, mensagemDeErro } from './texto';

describe('gerarSlug', () => {
  it('remove acentos, espaços e símbolos', () => {
    expect(gerarSlug('EP Agropecuária')).toBe('ep-agropecuaria');
    expect(gerarSlug('  Ithera — Saúde & Estética ')).toBe('ithera-saude-estetica');
  });
  it('nunca termina com hífen, mesmo cortado', () => {
    expect(gerarSlug('a'.repeat(59) + ' b')).not.toMatch(/-$/);
  });
});

describe('emailValido', () => {
  it('aceita e recusa formatos básicos', () => {
    expect(emailValido('vendedor@ep.com.br')).toBe(true);
    expect(emailValido('vendedor@ep')).toBe(false);
    expect(emailValido('sem arroba.com')).toBe(false);
  });
});

describe('mensagemDeErro', () => {
  it('traduz falta de permissão genérica', () => {
    expect(mensagemDeErro({ code: '42501', message: 'permission denied for function x' })).toBe('Você não tem permissão para isso.');
  });
  it('mantém a mensagem de regra do banco', () => {
    expect(mensagemDeErro({ code: 'P0001', message: 'A empresa precisa ter pelo menos um administrador ativo.' }))
      .toBe('A empresa precisa ter pelo menos um administrador ativo.');
  });
  it('usa o padrão quando não reconhece', () => {
    expect(mensagemDeErro(new Error('x'))).toBe('Não foi possível concluir. Tente de novo.');
  });
});
