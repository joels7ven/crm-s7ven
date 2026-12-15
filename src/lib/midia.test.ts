import { describe, expect, it } from 'vitest';
import { caminhoEnvio, formatarDuracao, formatarTamanho, formatoGravacao, tipoDoArquivo, validarArquivo } from './midia';

describe('anexos', () => {
  it('classifica pelo tipo do arquivo', () => {
    expect(tipoDoArquivo('image/jpeg')).toBe('imagem');
    expect(tipoDoArquivo('image/gif')).toBe('documento');
    expect(tipoDoArquivo('video/mp4')).toBe('video');
    expect(tipoDoArquivo('audio/webm;codecs=opus')).toBe('audio');
    expect(tipoDoArquivo('application/pdf')).toBe('documento');
    expect(tipoDoArquivo('')).toBe('documento');
  });
  it('recusa arquivo grande ou vazio', () => {
    expect(validarArquivo({ size: 17 * 1024 * 1024, type: 'image/png', name: 'a.png' })).toMatch(/16 MB/);
    expect(validarArquivo({ size: 0, type: 'image/png', name: 'a.png' })).toBe('Arquivo vazio.');
    expect(validarArquivo({ size: 100, type: 'image/png', name: 'a.png' })).toBeNull();
  });
  it('monta o caminho na pasta da conversa', () => {
    expect(caminhoEnvio('e', 'c', 'x', 'Orçamento.PDF', 'application/pdf')).toBe('e/c/envio-x.pdf');
    expect(caminhoEnvio('e', 'c', 'x', 'audio', 'audio/ogg;codecs=opus')).toBe('e/c/envio-x.ogg');
    expect(caminhoEnvio('e', 'c', 'x', 'sem-ext', 'application/x-y')).toBe('e/c/envio-x.bin');
  });
  it('escolhe o formato de gravação', () => {
    expect(formatoGravacao((m) => m.startsWith('audio/ogg')).ext).toBe('ogg');
    expect(formatoGravacao((m) => m.startsWith('audio/webm')).ext).toBe('webm');
    expect(formatoGravacao(() => false).mime).toBe('');
  });
  it('formata tamanho e duração', () => {
    expect(formatarTamanho(1536)).toBe('2 KB');
    expect(formatarTamanho(2.5 * 1024 * 1024)).toBe('2,5 MB');
    expect(formatarDuracao(75)).toBe('1:15');
  });
});
