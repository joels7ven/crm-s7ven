import { describe, expect, it } from 'vitest';
import { ehTema, resolverTema } from './tema';

describe('tema', () => {
  it('pessoal vence o da empresa; inválido cai no claro', () => {
    expect(resolverTema('s7ven', 'grafite')).toBe('s7ven');
    expect(resolverTema(null, 'grafite')).toBe('grafite');
    expect(resolverTema('rosa', undefined)).toBe('claro');
    expect(ehTema('grafite')).toBe(true);
    expect(ehTema('Grafite')).toBe(false);
  });
});
