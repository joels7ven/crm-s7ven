import { describe, expect, it } from 'vitest';
import { areaInicial, ehPapel, podeVerDesempenhoDaEquipe } from './papeis';

describe('papéis', () => {
  it('reconhece só papéis de empresa', () => {
    expect(ehPapel('vendedor')).toBe(true);
    expect(ehPapel('plataforma')).toBe(false);
    expect(ehPapel(null)).toBe(false);
  });

  it('R-40: vendedor não vê desempenho nominal da equipe', () => {
    expect(podeVerDesempenhoDaEquipe('vendedor')).toBe(false);
    expect(podeVerDesempenhoDaEquipe('financeiro')).toBe(false);
    expect(podeVerDesempenhoDaEquipe('gestor')).toBe(true);
    expect(podeVerDesempenhoDaEquipe('admin')).toBe(true);
  });

  it('leva cada papel para a sua área', () => {
    expect(areaInicial('admin')).toBe('/painel');
    expect(areaInicial('vendedor')).toBe('/caixa');
    expect(areaInicial('financeiro')).toBe('/interno');
  });
});
