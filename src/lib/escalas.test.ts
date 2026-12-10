import { describe, expect, it } from 'vitest';
import {
  descreverExpediente, descreverFeriado, estadoPresenca, paraEscala, paraExpediente, semana, textoPrazo, validarJanela, validarSemana,
} from './escalas';

describe('escalas', () => {
  it('valida janelas de horário', () => {
    expect(validarJanela('07:00', '18:00')).toBeNull();
    expect(validarJanela('00:00', '24:00')).toBeNull();
    expect(validarJanela('18:00', '07:00')).toMatch(/depois/);
    expect(validarJanela('7h', '18:00')).toMatch(/formato/);
  });

  it('monta a semana a partir do banco e volta para as RPCs', () => {
    const linhas = semana(
      [{ dia_semana: 1, abre: '07:00:00', fecha: '18:00:00' }, { dia_semana: 6, abre: '07:00:00', fecha: '12:00:00' }],
      [{ dia_semana: 1, inicio: '11:45:00', fim: '13:15:00' }],
    );
    expect(linhas).toHaveLength(7);
    expect(linhas[0]).toMatchObject({ ativo: true, abre: '07:00', fecha: '18:00', intervalos: [{ inicio: '11:45', fim: '13:15' }] });
    expect(linhas[6]?.ativo).toBe(false);
    expect(paraExpediente(linhas)).toEqual([{ dia: 1, abre: '07:00', fecha: '18:00' }, { dia: 6, abre: '07:00', fecha: '12:00' }]);
    expect(paraEscala(linhas)[0]).toEqual({ dia: 1, entrada: '07:00', saida: '18:00', intervalos: [{ inicio: '11:45', fim: '13:15' }] });
  });

  it('recusa almoço fora da jornada', () => {
    const linhas = semana([{ dia_semana: 6, abre: '07:00', fecha: '12:00' }], [{ dia_semana: 6, inicio: '11:45', fim: '13:15' }]);
    expect(validarSemana(linhas)).toMatch(/Sábado/);
  });

  it('descreve feriados fixos e móveis', () => {
    expect(descreverFeriado({ mes: 5, dia: 13, pascoa_offset: null })).toBe('13/05');
    expect(descreverFeriado({ mes: null, dia: null, pascoa_offset: -2 })).toBe('Páscoa −2 dias');
  });

  it('descreve o expediente no fuso de Cuiabá', () => {
    expect(descreverExpediente({ aberta: true, motivo: 'aberta', feriado: null, fecha_em: '2026-12-09T22:00:00Z', proxima_abertura: null }, 'America/Cuiaba'))
      .toBe('Aberta até 18:00');
    expect(descreverExpediente({ aberta: false, motivo: 'feriado', feriado: 'Natal', fecha_em: null, proxima_abertura: '2026-12-26T11:00:00Z' }, 'America/Cuiaba'))
      .toBe('Fechada · feriado (Natal) · abre sáb 07:00');
  });

  it('estado da presença', () => {
    const agora = new Date('2026-12-09T14:00:00Z');
    expect(estadoPresenca(null)).toBe('offline');
    expect(estadoPresenca({ online: true, modo: 'disponivel', pausa_ate: '2026-12-09T14:10:00Z' }, agora)).toBe('pausa');
    expect(estadoPresenca({ online: true, modo: 'externo', pausa_ate: '2026-12-09T13:00:00Z' }, agora)).toBe('externo');
  });

  it('prazo da primeira resposta', () => {
    const agora = new Date('2026-12-09T14:00:00Z');
    expect(textoPrazo('2026-12-09T14:03:00Z', agora)).toEqual({ texto: 'responder em 3 min', atrasado: false });
    expect(textoPrazo('2026-12-09T13:58:00Z', agora)).toEqual({ texto: 'atrasado 2 min', atrasado: true });
  });
});
