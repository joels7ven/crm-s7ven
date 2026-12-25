import { describe, expect, it } from 'vitest';
import { LIMITE_FILA_MIN, LIMITE_RESPOSTA_MIN, fraseDoMomento, mediaPrimeiraResposta, montarAtencao, type AtendimentoPainel, type ConversaPainel } from './painel';

const agora = new Date('2026-12-25T15:00:00Z').getTime();
const antes = (min: number) => new Date(agora - min * 60000).toISOString();
const base = { agora, feedbacks: [], nomeConversa: () => 'Maria', nomeVendedor: () => 'João', lojaAberta: true, alguemDisponivel: true };
const item = (c: Partial<ConversaPainel>, a: Partial<AtendimentoPainel>) => ({
  c: { id: 'c1', ultima_mensagem_em: antes(1), ultima_origem: 'cliente', ...c },
  a: { status: 'fila', responsavel_id: null, chegou_em: antes(1), prazo_resposta_em: null, resposta_atribuicao_em: null, ...a },
});

describe('montarAtencao', () => {
  it('nada a avisar quando está tudo dentro do normal', () => {
    expect(montarAtencao({ ...base, lista: [item({}, {})] })).toEqual([]);
  });
  it('fila acima do limite vira aviso', () => {
    const r = montarAtencao({ ...base, lista: [item({}, { chegou_em: antes(LIMITE_FILA_MIN + 1) })] });
    expect(r.map((i) => [i.titulo, i.nivel])).toEqual([['Esperando na fila', 'aviso']]);
  });
  it('cliente sem resposta acima do limite vira aviso', () => {
    const r = montarAtencao({ ...base, lista: [item({ ultima_mensagem_em: antes(LIMITE_RESPOSTA_MIN) }, { status: 'em_atendimento', responsavel_id: 'v1' })] });
    expect(r[0]?.titulo).toBe('Cliente sem resposta');
  });
  it('prazo estourado vem antes dos avisos', () => {
    const r = montarAtencao({ ...base, lista: [
      item({ id: 'a' }, { chegou_em: antes(30) }),
      item({ id: 'b' }, { status: 'em_atendimento', responsavel_id: 'v1', prazo_resposta_em: antes(2) }),
    ] });
    expect(r.map((i) => i.titulo)).toEqual(['Prazo estourado', 'Esperando na fila']);
  });
  it('loja aberta com fila e ninguém disponível é perigo', () => {
    const r = montarAtencao({ ...base, alguemDisponivel: false, lista: [item({}, {})] });
    expect(r[0]).toMatchObject({ titulo: 'Ninguém disponível', nivel: 'perigo' });
  });
  it('reclamação não lida é perigo; elogio e lidas ficam fora', () => {
    const r = montarAtencao({ ...base, lista: [], feedbacks: [
      { id: 1, criado_em: antes(3), lido_em: null, detalhes: { tipo: 'reclamacao', texto: 'Demorou demais', conversa_id: 'c1' } },
      { id: 2, criado_em: antes(3), lido_em: null, detalhes: { tipo: 'elogio', texto: 'Ótimo' } },
      { id: 3, criado_em: antes(3), lido_em: antes(1), detalhes: { tipo: 'critica', texto: 'x' } },
    ] });
    expect(r).toHaveLength(1);
    expect(r[0]).toMatchObject({ titulo: 'Reclamação', nivel: 'perigo', alertaId: 1 });
  });
});

describe('fraseDoMomento', () => {
  it('chama pelo nome conforme o nível', () => {
    expect(fraseDoMomento('Gustavo', []).texto).toBe('Tudo sob controle, Gustavo. Ninguém esperando além do normal.');
    expect(fraseDoMomento('Gustavo', [{ chave: 'x', nivel: 'perigo', titulo: '', texto: '', minutos: 0, acao: '' }]).texto)
      .toBe('Gustavo, atenção: 1 situação precisa de você agora.');
  });
});

describe('mediaPrimeiraResposta', () => {
  it('ignora quem não foi respondido', () => {
    expect(mediaPrimeiraResposta([{ chegou_em: antes(10), primeira_resposta_em: antes(6) }, { chegou_em: antes(5), primeira_resposta_em: null }])).toBe(4);
    expect(mediaPrimeiraResposta([])).toBeNull();
  });
});
