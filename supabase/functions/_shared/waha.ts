// Normalização dos eventos da WAHA (motor GOWS, versão 2026.10.1) para o formato do banco.
// Código puro, sem APIs do Deno: é testado pelo Vitest (waha.test.ts) e usado pela edge function waha-entrada.
// Regras: R-10 (empresa vem do canal, não daqui), R-11 (id_externo), R-14 (resposta pelo celular).

export type Origem = 'cliente' | 'celular' | 'automacao';
export type TipoMensagem =
  | 'texto' | 'audio' | 'imagem' | 'video' | 'documento' | 'figurinha' | 'localizacao' | 'contato' | 'outro';

export type MensagemNormalizada = {
  id_externo: string;
  direcao: 'entrada' | 'saida';
  origem: Origem;
  tipo: TipoMensagem;
  texto: string | null;
  enviada_em: number;
  jids: string[];
  telefone: string | null;
  nome_whatsapp: string | null;
  tem_midia: boolean;
  midia_url: string | null;
  midia_mime: string | null;
  midia_nome: string | null;
};

export type ResultadoNormalizacao =
  | { ok: true; mensagem: MensagemNormalizada }
  | { ok: false; motivo: string };

type Obj = Record<string, unknown>;
const obj = (v: unknown): Obj => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Obj) : {});
const txt = (v: unknown): string => (typeof v === 'string' ? v : v == null ? '' : String(v));

/**
 * Converte um endereço do WhatsApp para a forma canônica guardada no banco:
 * telefone → "<dígitos>@c.us" (sem o ":36" do aparelho); LID → "<id>@lid".
 * Grupos, status, canais (newsletter) e vazios → null.
 */
export function jidCanonico(jid: unknown): string | null {
  const j = txt(jid).trim().toLowerCase();
  const m = /^([^@:]+)(?::\d+)?@(c\.us|s\.whatsapp\.net|lid)$/.exec(j);
  if (!m || !m[1]) return null;
  if (m[2] === 'lid') return /^[0-9a-z._-]+$/.test(m[1]) ? `${m[1]}@lid` : null;
  return /^[0-9]{8,15}$/.test(m[1]) ? `${m[1]}@c.us` : null;
}

export function telefoneDoJid(jid: string | null): string | null {
  if (!jid || !jid.endsWith('@c.us')) return null;
  return jid.slice(0, -'@c.us'.length);
}

function ehConversaIgnorada(jid: string): boolean {
  const j = jid.toLowerCase();
  return j.endsWith('@g.us') || j.endsWith('@newsletter') || j.endsWith('@broadcast') || j === 'status@broadcast';
}

function tipoDa(p: Obj, info: Obj): TipoMensagem {
  const media = obj(p.media);
  const mime = txt(media.mimetype).toLowerCase();
  const tipoGows = txt(info.MediaType).toLowerCase();
  if (p.location) return 'localizacao';
  if (Array.isArray(p.vCards) && p.vCards.length > 0) return 'contato';
  if (!p.hasMedia) return 'texto';
  if (tipoGows === 'sticker' || mime === 'image/webp') return 'figurinha';
  if (mime.startsWith('audio/') || tipoGows === 'ptt' || tipoGows === 'audio') return 'audio';
  if (mime.startsWith('image/') || tipoGows === 'image') return 'imagem';
  if (mime.startsWith('video/') || tipoGows === 'video' || tipoGows === 'gif') return 'video';
  if (mime.startsWith('application/') || mime.startsWith('text/') || tipoGows === 'document') return 'documento';
  return 'outro';
}

/** Normaliza o corpo de um evento `message` / `message.any`. */
export function normalizarMensagem(corpo: unknown): ResultadoNormalizacao {
  const body = obj(corpo);
  const p = obj(body.payload);
  const data = obj(p._data);
  const info = obj(data.Info);

  const idExterno = txt(p.id).trim();
  if (!idExterno) return { ok: false, motivo: 'sem id da mensagem' };

  const fromMe = p.fromMe === true;
  const chatBruto = txt((fromMe ? p.to : p.from) || info.Chat);
  if (!chatBruto) return { ok: false, motivo: 'sem conversa' };
  if (ehConversaIgnorada(chatBruto) || info.IsGroup === true) return { ok: false, motivo: 'grupo, status ou canal' };

  const chat = jidCanonico(chatBruto);
  const alt = jidCanonico(fromMe ? info.RecipientAlt : info.SenderAlt);
  const jids = [chat, alt].filter((j): j is string => Boolean(j));
  if (jids.length === 0) return { ok: false, motivo: 'endereço do contato não reconhecido' };
  const telefone = telefoneDoJid(chat) ?? telefoneDoJid(alt);

  const origem: Origem = !fromMe ? 'cliente' : txt(p.source) === 'app' ? 'celular' : 'automacao';
  const media = obj(p.media);
  const temMidia = p.hasMedia === true;
  const nome = txt(info.PushName || data.notifyName || p.notifyName).trim();
  const ts = Number(p.timestamp);

  return {
    ok: true,
    mensagem: {
      id_externo: idExterno.slice(0, 200),
      direcao: fromMe ? 'saida' : 'entrada',
      origem,
      tipo: tipoDa(p, info),
      texto: txt(p.body).trim() || null,
      enviada_em: Number.isFinite(ts) && ts > 0 ? ts : Math.floor(Date.now() / 1000),
      jids,
      telefone,
      nome_whatsapp: !fromMe && nome ? nome.slice(0, 120) : null,
      tem_midia: temMidia,
      midia_url: temMidia ? txt(media.url) || null : null,
      midia_mime: temMidia ? txt(media.mimetype) || null : null,
      midia_nome: temMidia ? txt(media.filename) || null : null,
    },
  };
}

/**
 * A WAHA monta a URL da mídia com o endereço interno dela. Troca a origem pela URL pública do canal
 * e aceita só caminhos da própria API (/api/...), para a função nunca baixar de outro servidor.
 */
export function urlMidiaNoCanal(urlMidia: string, urlBase: string): string | null {
  // A WAHA da EP manda a URL sem o protocolo (ex.: "servidor/api/files/..."). Por isso não usamos new URL():
  // pegamos o trecho a partir do primeiro "/api/" e colamos na URL pública do canal.
  const texto = String(urlMidia ?? '').trim();
  const i = texto.indexOf('/api/');
  if (i < 0) return null;
  const caminho = texto.slice(i);
  if (/\s|\.\.\//.test(caminho)) return null;
  return urlBase.replace(/\/+$/, '') + caminho;
}

const EXTENSOES: Record<string, string> = {
  'audio/ogg': 'ogg', 'audio/mpeg': 'mp3', 'audio/mp4': 'm4a', 'audio/aac': 'aac', 'audio/amr': 'amr',
  'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif',
  'video/mp4': 'mp4', 'video/3gpp': '3gp', 'application/pdf': 'pdf',
};

export function extensaoDoMime(mime: string | null): string {
  const base = (mime ?? '').split(';')[0]?.trim().toLowerCase() ?? '';
  return EXTENSOES[base] ?? 'bin';
}

/** Id curto de uma mensagem apagada (message.revoked), em qualquer formato que a WAHA mande. */
export function idApagado(corpo: unknown): string | null {
  const p = obj(obj(corpo).payload);
  const id = txt(p.revokedMessageId || obj(p.before).id).trim();
  return id || null;
}

/** Compara em tempo constante (assinatura HMAC em hexadecimal). */
export function iguaisTempoConstante(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let dif = 0;
  for (let i = 0; i < a.length; i += 1) dif |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return dif === 0;
}

/**
 * Id da mensagem devolvido pelo POST /api/sendText, no mesmo formato do webhook ("true_<chat>_<id>").
 * Cada motor da WAHA responde de um jeito; sem id confiável volta null e o banco vincula pelo texto.
 */
export function idDoEnvio(resposta: unknown): string | null {
  const r = obj(resposta);
  const direto = r.id;
  if (typeof direto === 'string' && /^(true|false)_.+_.+/.test(direto)) return direto;
  const serializado = txt(obj(direto)._serialized);
  if (/^(true|false)_.+_.+/.test(serializado)) return serializado;
  return null;
}
