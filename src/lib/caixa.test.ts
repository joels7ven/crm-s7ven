import { describe, expect, it } from 'vitest';
import { formatarMomento, formatarTelefone, nomeDoContato, situacaoCanal } from './caixa';

describe('caixa', () => {
  it('formata telefone brasileiro', () => {
    expect(formatarTelefone('556599627715')).toBe('+55 (65) 9962-7715');
    expect(formatarTelefone('5565999627715')).toBe('+55 (65) 99962-7715');
    expect(formatarTelefone('556533260020')).toBe('+55 (65) 3326-0020');
    expect(formatarTelefone('14155550100')).toBe('+14155550100');
    expect(formatarTelefone(null)).toBe('');
  });

  it('nome do contato: editado → WhatsApp → telefone', () => {
    expect(nomeDoContato({ nome: 'João', nome_whatsapp: 'Jão', telefone: '556599627715' })).toBe('João');
    expect(nomeDoContato({ nome: null, nome_whatsapp: 'Jão', telefone: '556599627715' })).toBe('Jão');
    expect(nomeDoContato({ telefone: '556599627715' })).toBe('+55 (65) 9962-7715');
    expect(nomeDoContato({})).toBe('Contato sem número');
  });

  it('hora no fuso da empresa (Cuiabá)', () => {
    const agora = new Date('2026-12-09T15:00:00Z');
    expect(formatarMomento('2026-12-09T14:05:00Z', 'America/Cuiaba', agora)).toBe('10:05');
    expect(formatarMomento('2026-12-08T14:05:00Z', 'America/Cuiaba', agora)).toBe('08/12 10:05');
    // 02:00 UTC do dia 9 ainda é dia 8 em Cuiabá.
    expect(formatarMomento('2026-12-09T02:00:00Z', 'America/Cuiaba', agora)).toBe('08/12 22:00');
  });

  it('saúde do canal', () => {
    const agora = new Date('2026-12-09T15:00:00Z');
    expect(situacaoCanal({ ativo: false, ultimo_evento_em: null, status_sessao: null }, agora).nivel).toBe('desligado');
    expect(situacaoCanal({ ativo: true, ultimo_evento_em: null, status_sessao: null }, agora).nivel).toBe('atencao');
    expect(situacaoCanal({ ativo: true, ultimo_evento_em: '2026-12-09T14:50:00Z', status_sessao: 'WORKING' }, agora))
      .toEqual({ nivel: 'ok', texto: 'Último evento há 10 min' });
    expect(situacaoCanal({ ativo: true, ultimo_evento_em: '2026-12-09T14:50:00Z', status_sessao: 'FAILED' }, agora).nivel).toBe('erro');
    expect(situacaoCanal({ ativo: true, ultimo_evento_em: '2026-12-08T15:00:00Z', status_sessao: null }, agora).nivel).toBe('erro');
  });
});
