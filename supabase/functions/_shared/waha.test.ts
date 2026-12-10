import { describe, expect, it } from 'vitest';
import { extensaoDoMime, iguaisTempoConstante, idApagado, idDoEnvio, jidCanonico, normalizarMensagem, urlMidiaNoCanal } from './waha';

// Formato real do GOWS (2026.10.1), com dados fictícios.
const recebida = {
  id: 'evt_01x', event: 'message.any', session: 'sessao_teste',
  payload: {
    id: 'false_255315052380346@lid_AC2F', timestamp: 1796782036, from: '255315052380346@lid', fromMe: false,
    source: 'app', body: ' Tem ração? ', to: null, hasMedia: false, media: null,
    _data: { Info: { Chat: '255315052380346@lid', IsGroup: false, SenderAlt: '556599990000@s.whatsapp.net', RecipientAlt: '', PushName: 'Cliente Teste', MediaType: '' } },
  },
};

describe('jidCanonico', () => {
  it('normaliza telefone e remove o aparelho', () => {
    expect(jidCanonico('556533260020:36@s.whatsapp.net')).toBe('556533260020@c.us');
    expect(jidCanonico('556599990000@c.us')).toBe('556599990000@c.us');
  });
  it('mantém LID', () => expect(jidCanonico('255315052380346@lid')).toBe('255315052380346@lid'));
  it('recusa grupo e vazio', () => {
    expect(jidCanonico('1203630@g.us')).toBeNull();
    expect(jidCanonico('')).toBeNull();
  });
});

describe('normalizarMensagem', () => {
  it('mensagem do cliente com LID e telefone no SenderAlt', () => {
    const r = normalizarMensagem(recebida);
    expect(r.ok).toBe(true);
    if (!r.ok) return;
    expect(r.mensagem).toMatchObject({
      direcao: 'entrada', origem: 'cliente', tipo: 'texto', texto: 'Tem ração?',
      jids: ['255315052380346@lid', '556599990000@c.us'], telefone: '556599990000', nome_whatsapp: 'Cliente Teste',
    });
  });

  it('resposta pelo celular da loja (R-14)', () => {
    const r = normalizarMensagem({
      payload: { ...recebida.payload, id: 'true_x', fromMe: true, source: 'app', from: '556533260020@c.us', to: '255315052380346@lid',
        _data: { Info: { Chat: '255315052380346@lid', RecipientAlt: '', PushName: 'Loja' } } },
    });
    expect(r.ok && r.mensagem.origem).toBe('celular');
    expect(r.ok && r.mensagem.direcao).toBe('saida');
    expect(r.ok && r.mensagem.nome_whatsapp).toBeNull();
    expect(r.ok && r.mensagem.jids).toEqual(['255315052380346@lid']);
  });

  it('mensagem do bot (API) vira automação', () => {
    const r = normalizarMensagem({ payload: { ...recebida.payload, id: 'true_y', fromMe: true, source: 'api', to: '556599990000@c.us' } });
    expect(r.ok && r.mensagem.origem).toBe('automacao');
    expect(r.ok && r.mensagem.telefone).toBe('556599990000');
  });

  it('áudio do GOWS', () => {
    const r = normalizarMensagem({ payload: { ...recebida.payload, hasMedia: true, body: '',
      media: { url: 'http://waha:3000/api/files/s/a.oga', mimetype: 'audio/ogg; codecs=opus' },
      _data: { Info: { ...recebida.payload._data.Info, MediaType: 'ptt' } } } });
    expect(r.ok && r.mensagem.tipo).toBe('audio');
    expect(r.ok && r.mensagem.texto).toBeNull();
    expect(r.ok && r.mensagem.tem_midia).toBe(true);
  });

  it('figurinha, imagem, PDF e localização', () => {
    const com = (mime: string, extra: Record<string, unknown> = {}) =>
      normalizarMensagem({ payload: { ...recebida.payload, hasMedia: true, media: { url: 'x', mimetype: mime }, ...extra } });
    const tipo = (r: ReturnType<typeof normalizarMensagem>) => (r.ok ? r.mensagem.tipo : null);
    expect(tipo(com('image/webp'))).toBe('figurinha');
    expect(tipo(com('image/jpeg'))).toBe('imagem');
    expect(tipo(com('application/pdf'))).toBe('documento');
    expect(tipo(normalizarMensagem({ payload: { ...recebida.payload, location: { latitude: 1 } } }))).toBe('localizacao');
  });

  it('ignora grupo, status e evento sem id', () => {
    expect(normalizarMensagem({ payload: { ...recebida.payload, from: '1203@g.us' } }).ok).toBe(false);
    expect(normalizarMensagem({ payload: { ...recebida.payload, from: 'status@broadcast' } }).ok).toBe(false);
    expect(normalizarMensagem({ payload: { ...recebida.payload, id: '' } }).ok).toBe(false);
    expect(normalizarMensagem(null).ok).toBe(false);
  });
});

describe('mídia e segurança', () => {
  it('troca o endereço interno pelo público e só aceita /api/', () => {
    expect(urlMidiaNoCanal('http://172.18.0.5:3000/api/files/s/a.oga?x=1', 'https://waha.exemplo/'))
      .toBe('https://waha.exemplo/api/files/s/a.oga?x=1');
    expect(urlMidiaNoCanal('waha.exemplo/api/files/sessao/a.oga', 'https://waha.exemplo'))
      .toBe('https://waha.exemplo/api/files/sessao/a.oga');
    expect(urlMidiaNoCanal('https://outro.site/roubo', 'https://waha.exemplo')).toBeNull();
    expect(urlMidiaNoCanal('x/api/../../segredo', 'https://waha.exemplo')).toBeNull();
    expect(urlMidiaNoCanal('não é url', 'https://waha.exemplo')).toBeNull();
  });
  it('extensão pelo mime', () => {
    expect(extensaoDoMime('audio/ogg; codecs=opus')).toBe('ogg');
    expect(extensaoDoMime(null)).toBe('bin');
  });
  it('id da mensagem apagada', () => {
    expect(idApagado({ payload: { revokedMessageId: 'ABC' } })).toBe('ABC');
    expect(idApagado({ payload: { before: { id: 'false_x_ABC' } } })).toBe('false_x_ABC');
    expect(idApagado({})).toBeNull();
  });
  it('comparação de assinatura', () => {
    expect(iguaisTempoConstante('abc', 'abc')).toBe(true);
    expect(iguaisTempoConstante('abc', 'abd')).toBe(false);
    expect(iguaisTempoConstante('abc', 'ab')).toBe(false);
  });
});

describe('idDoEnvio', () => {
  it('aceita id em texto ou serializado, no formato do webhook', () => {
    expect(idDoEnvio({ id: 'true_556599000001@c.us_3EB0AA' })).toBe('true_556599000001@c.us_3EB0AA');
    expect(idDoEnvio({ id: { _serialized: 'true_255315052380346@lid_3EB0BB' } })).toBe('true_255315052380346@lid_3EB0BB');
  });
  it('sem id confiável volta null (o banco vincula pelo texto)', () => {
    expect(idDoEnvio({ key: { id: '3EB0CC' } })).toBeNull();
    expect(idDoEnvio({ id: '3EB0CC' })).toBeNull();
    expect(idDoEnvio(null)).toBeNull();
  });
});
