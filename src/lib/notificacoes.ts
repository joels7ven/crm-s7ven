// Notificações da Caixa (escopo v2 §3.11): cartão no canto da tela, notificação do sistema e som.
// - Tela em foco: cartão dentro do app (canto inferior direito).
// - Tela em segundo plano ou minimizada: notificação do sistema (Windows/macOS/Android), se o usuário permitiu.
// - Título da aba ganha o contador "(3) Chat Closer" enquanto houver aviso não visto.
// Com push ativo, o service worker é o único responsável pelo aviso do sistema.

export type Aviso = {
  id: string;
  titulo: string;
  texto: string;
  /** Nome para as iniciais do avatar. */
  nome?: string;
  /** Canal (whatsapp, instagram...) para o ícone. */
  rede?: string;
  conversaId?: string;
  tipo: 'mensagem' | 'nova_conversa' | 'alerta' | 'mencao';
};

type Ouvinte = (a: Aviso) => void;
const ouvintes = new Set<Ouvinte>();
let naoVistos = 0;
const tituloBase = typeof document === 'undefined' ? 'Chat Closer' : document.title;

function ler(chave: string, padrao: string): string {
  try {
    return window.localStorage.getItem(chave) ?? padrao;
  } catch {
    return padrao;
  }
}
function gravar(chave: string, valor: string) {
  try {
    window.localStorage.setItem(chave, valor);
  } catch {
    /* sem armazenamento: vale só nesta aba */
  }
}

export function somLigado(): boolean {
  return ler('cc-som', 'sim') === 'sim';
}
export function definirSom(ligado: boolean) {
  gravar('cc-som', ligado ? 'sim' : 'nao');
}

export function permissaoSistema(): NotificationPermission | 'indisponivel' {
  return typeof Notification === 'undefined' ? 'indisponivel' : Notification.permission;
}

export async function pedirPermissao(): Promise<NotificationPermission | 'indisponivel'> {
  if (typeof Notification === 'undefined') return 'indisponivel';
  if (Notification.permission !== 'default') return Notification.permission;
  try {
    return await Notification.requestPermission();
  } catch {
    return Notification.permission;
  }
}

export function ouvirAvisos(fn: Ouvinte): () => void {
  ouvintes.add(fn);
  return () => {
    ouvintes.delete(fn);
  };
}

let audio: AudioContext | null = null;
function tocar() {
  if (!somLigado()) return;
  try {
    const Ctx = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctx) return;
    audio = audio ?? new Ctx();
    const agora = audio.currentTime;
    [880, 1320].forEach((freq, i) => {
      const o = audio!.createOscillator();
      const g = audio!.createGain();
      o.type = 'sine';
      o.frequency.value = freq;
      g.gain.setValueAtTime(0.0001, agora + i * 0.12);
      g.gain.exponentialRampToValueAtTime(0.18, agora + i * 0.12 + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, agora + i * 0.12 + 0.18);
      o.connect(g).connect(audio!.destination);
      o.start(agora + i * 0.12);
      o.stop(agora + i * 0.12 + 0.2);
    });
  } catch {
    /* navegador sem áudio liberado ainda */
  }
}

function atualizarTitulo() {
  if (typeof document === 'undefined') return;
  document.title = naoVistos > 0 ? `(${naoVistos}) ${tituloBase}` : tituloBase;
}

if (typeof document !== 'undefined') {
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) {
      naoVistos = 0;
      atualizarTitulo();
    }
  });
  window.addEventListener('focus', () => {
    naoVistos = 0;
    atualizarTitulo();
  });
}

/** Mostra um aviso: cartão no app sempre; notificação do sistema quando a tela não está em foco. */
export function avisar(a: Aviso, aoClicar?: () => void) {
  const emFoco = typeof document !== 'undefined' && !document.hidden && document.hasFocus();
  tocar();
  ouvintes.forEach((fn) => fn(a));
  if (emFoco) return;
  naoVistos += 1;
  atualizarTitulo();
  if (ler('cc-push-ativo', 'nao') === 'sim') return;
  if (permissaoSistema() !== 'granted') return;
  try {
    const n = new Notification(a.titulo, {
      body: a.texto,
      tag: a.conversaId ? `cc-${a.conversaId}` : `cc-${a.id}`,
      icon: a.rede ? `/canais/${a.rede}.webp` : undefined,
    });
    n.onclick = () => {
      window.focus();
      aoClicar?.();
      n.close();
    };
  } catch {
    /* alguns navegadores só permitem notificação pelo service worker */
  }
}

/** Iniciais para o avatar do cartão: "Fernanda Lima" → "FL". */
export function iniciais(nome: string | undefined | null): string {
  const partes = (nome ?? '').trim().split(/\s+/).filter((p) => /[\p{L}\p{N}]/u.test(p));
  if (partes.length === 0) return '?';
  const primeira = partes[0]?.[0] ?? '';
  const ultima = partes.length > 1 ? (partes[partes.length - 1]?.[0] ?? '') : '';
  return (primeira + ultima).toUpperCase();
}

/** Texto curto da prévia: "[áudio]" quando não há texto. */
export function previaCurta(texto: string | null | undefined, max = 90): string {
  const t = (texto ?? '').replace(/\s+/g, ' ').trim();
  if (!t) return 'Nova mensagem';
  return t.length > max ? `${t.slice(0, max - 1)}…` : t;
}
