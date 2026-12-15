// Anexos da Caixa: foto, vídeo, documento e áudio. Funções puras, testadas em midia.test.ts.

export type TipoMidia = 'imagem' | 'video' | 'audio' | 'documento';

export const LIMITE_BYTES = 16 * 1024 * 1024;

const IMAGENS = ['image/jpeg', 'image/png', 'image/webp'];
const VIDEOS = ['video/mp4', 'video/3gpp'];
const AUDIOS = ['audio/ogg', 'audio/webm', 'audio/mpeg', 'audio/mp4', 'audio/aac'];

/** Como o arquivo vai para o WhatsApp. Foto e vídeo em formato aceito viram mídia; o resto vai como documento. */
export function tipoDoArquivo(mime: string | null | undefined): TipoMidia {
  const base = (mime ?? '').split(';')[0]?.trim().toLowerCase() ?? '';
  if (IMAGENS.includes(base)) return 'imagem';
  if (VIDEOS.includes(base)) return 'video';
  if (AUDIOS.includes(base)) return 'audio';
  return 'documento';
}

export function validarArquivo(arquivo: { size: number; type: string; name: string }): string | null {
  if (arquivo.size <= 0) return 'Arquivo vazio.';
  if (arquivo.size > LIMITE_BYTES) return `Arquivo grande demais (${formatarTamanho(arquivo.size)}). O máximo é 16 MB.`;
  return null;
}

export function formatarTamanho(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
}

const EXTENSOES: Record<string, string> = {
  'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'video/mp4': 'mp4', 'video/3gpp': '3gp',
  'audio/ogg': 'ogg', 'audio/webm': 'webm', 'audio/mpeg': 'mp3', 'audio/mp4': 'm4a', 'audio/aac': 'aac', 'application/pdf': 'pdf',
};

/** Caminho no bucket: <empresa>/<conversa>/envio-<id>.<ext> (a pasta da conversa é o que libera o acesso). */
export function caminhoEnvio(empresaId: string, conversaId: string, id: string, nome: string, mime: string): string {
  const daExtensao = /\.([a-z0-9]{1,8})$/i.exec(nome)?.[1]?.toLowerCase();
  const ext = daExtensao ?? EXTENSOES[(mime.split(';')[0] ?? '').trim().toLowerCase()] ?? 'bin';
  return `${empresaId}/${conversaId}/envio-${id}.${ext}`;
}

/** Formato de gravação: OGG/Opus quando o navegador grava direto (é o do WhatsApp); senão WebM ou MP4 (o WhatsApp converte). */
export function formatoGravacao(suporta: (mime: string) => boolean): { mime: string; ext: string } {
  for (const [mime, ext] of [['audio/ogg;codecs=opus', 'ogg'], ['audio/webm;codecs=opus', 'webm'], ['audio/mp4', 'm4a']] as const) {
    if (suporta(mime)) return { mime, ext };
  }
  return { mime: '', ext: 'webm' };
}

export function formatarDuracao(segundos: number): string {
  const s = Math.max(0, Math.floor(segundos));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}
