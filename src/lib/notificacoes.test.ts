import { describe, expect, it } from 'vitest';
import { iniciais, previaCurta } from './notificacoes';

describe('notificacoes', () => {
  it('iniciais do avatar', () => {
    expect(iniciais('Fernanda Lima')).toBe('FL');
    expect(iniciais('joão')).toBe('J');
    expect(iniciais('Maria da Silva Souza')).toBe('MS');
    expect(iniciais('  ')).toBe('?');
    expect(iniciais('🐶 Pet Shop')).toBe('PS');
  });
  it('prévia curta', () => {
    expect(previaCurta(null)).toBe('Nova mensagem');
    expect(previaCurta('Bom   dia\ntem ração?')).toBe('Bom dia tem ração?');
    expect(previaCurta('x'.repeat(100), 10)).toBe(`${'x'.repeat(9)}…`);
  });
});
