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

describe('caixa final', () => {
  it('rótulo da IA usa o nome da empresa', async () => {
    const { rotuloAutor } = await import('./caixa');
    expect(rotuloAutor('automacao', 'Atendimento EP')).toBe('Atendimento EP');
    expect(rotuloAutor('automacao', null)).toBe('Automação');
    expect(rotuloAutor('vendedor', 'x', 'Jozélio')).toBe('Jozélio');
  });
  it('tira a assinatura só quando é do autor', async () => {
    const { tirarAssinatura } = await import('./caixa');
    expect(tirarAssinatura('*Jozélio Ciríaco:*\nTenho sim', 'Jozélio Ciríaco')).toBe('Tenho sim');
    expect(tirarAssinatura('*Atendimento EP:*\nOlá', 'Atendimento EP')).toBe('Olá');
    expect(tirarAssinatura('*Promoção:*\nHoje', 'Jozélio')).toBe('*Promoção:*\nHoje');
    expect(tirarAssinatura('Sem assinatura', 'Jozélio')).toBe('Sem assinatura');
  });
  it('prévia da assinatura', async () => {
    const { previaAssinatura } = await import('./caixa');
    expect(previaAssinatura('Jozélio *C*', true)).toBe('*Jozélio C:*');
    expect(previaAssinatura('Jozélio', false)).toBeNull();
    expect(previaAssinatura('  ', true)).toBeNull();
  });
  it('sugere respostas rápidas pela barra', async () => {
    const { sugerirRespostas } = await import('./caixa');
    const lista = [{ id: '1', atalho: 'entrega-hoje', texto: 'a' }, { id: '2', atalho: 'pix', texto: 'b' }, { id: '3', atalho: 'horario-entrega', texto: 'c' }];
    expect(sugerirRespostas('/', lista).length).toBe(3);
    expect(sugerirRespostas('/entr', lista).map((r) => r.atalho)).toEqual(['entrega-hoje', 'horario-entrega']);
    expect(sugerirRespostas('oi /pix', lista)).toEqual([]);
  });
  it('troca {{nome}} pelo primeiro nome', async () => {
    const { aplicarResposta } = await import('./caixa');
    expect(aplicarResposta('Oi {{nome}}, tudo bem?', 'Carlos Mendes')).toBe('Oi Carlos, tudo bem?');
    expect(aplicarResposta('Oi {{nome}}, tudo bem?', '+55 (65) 9999')).toBe('Oi, tudo bem?');
    expect(aplicarResposta('Oi {{ nome }}!', null)).toBe('Oi!');
  });
});

describe('tela inicial', () => {
  it('saudação pelo horário da empresa e minutos de espera', async () => {
    const { saudacao, minutosDesde } = await import('../pages/PainelInicio');
    expect(saudacao('America/Cuiaba', new Date('2026-12-24T13:00:00Z'))).toBe('Bom dia');
    expect(saudacao('America/Cuiaba', new Date('2026-12-24T17:00:00Z'))).toBe('Boa tarde');
    expect(saudacao('America/Cuiaba', new Date('2026-12-24T23:30:00Z'))).toBe('Boa noite');
    expect(minutosDesde('2026-12-24T13:00:00Z', Date.parse('2026-12-24T13:04:30Z'))).toBe(4);
    expect(minutosDesde(null)).toBe(0);
  });
});
