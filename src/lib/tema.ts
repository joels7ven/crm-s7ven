// Tema visual (P3). Três direções aprovadas: A · Claro operacional, B · Grafite e âmbar, C · Família S7ven.
// Ordem: tema pessoal do usuário → tema da empresa aberta → claro. O valor fica salvo no banco
// (perfis.tema e empresas.tema); o navegador guarda só uma cópia para não piscar ao abrir.

export const TEMAS = ['claro', 'grafite', 's7ven'] as const;
export type Tema = (typeof TEMAS)[number];

export const ROTULO_TEMA: Record<Tema, string> = {
  claro: 'Claro operacional',
  grafite: 'Grafite e âmbar',
  s7ven: 'Família S7ven',
};

const FONTES: Record<Tema, string> = {
  claro: 'family=Inter+Tight:wght@500;600;700&family=Inter:wght@400;500;600',
  grafite: 'family=Manrope:wght@600;700;800&family=IBM+Plex+Sans:wght@400;500;600&family=IBM+Plex+Mono:wght@400;500',
  s7ven: 'family=Urbanist:wght@600;700;800&family=Montserrat:wght@400;500;600',
};

export function ehTema(v: unknown): v is Tema {
  return typeof v === 'string' && (TEMAS as readonly string[]).includes(v);
}

/** Tema que vale agora. */
export function resolverTema(pessoal: string | null | undefined, empresa: string | null | undefined): Tema {
  if (ehTema(pessoal)) return pessoal;
  if (ehTema(empresa)) return empresa;
  return 'claro';
}

function ler(chave: string): string | null {
  try {
    return window.localStorage.getItem(chave);
  } catch {
    return null;
  }
}
function gravar(chave: string, valor: string | null) {
  try {
    if (valor) window.localStorage.setItem(chave, valor);
    else window.localStorage.removeItem(chave);
  } catch {
    /* navegador sem armazenamento: só não guarda a cópia */
  }
}

let pessoal: string | null = typeof window === 'undefined' ? null : ler('cc-tema-pessoal');
let daEmpresa: string | null = typeof window === 'undefined' ? null : ler('cc-tema-empresa');

function aplicar() {
  if (typeof document === 'undefined') return;
  const tema = resolverTema(pessoal, daEmpresa);
  document.documentElement.dataset.tema = tema;
  const cor = getComputedStyle(document.documentElement).getPropertyValue('--superficie').trim();
  if (cor) document.querySelector('meta[name="theme-color"]')?.setAttribute('content', cor);
  const id = `fontes-${tema}`;
  if (!document.getElementById(id)) {
    const link = document.createElement('link');
    link.id = id;
    link.rel = 'stylesheet';
    link.href = `https://fonts.googleapis.com/css2?${FONTES[tema]}&display=swap`;
    document.head.appendChild(link);
  }
}

export function definirTemaPessoal(tema: string | null) {
  pessoal = ehTema(tema) ? tema : null;
  gravar('cc-tema-pessoal', pessoal);
  aplicar();
}

export function definirTemaDaEmpresa(tema: string | null) {
  daEmpresa = ehTema(tema) ? tema : null;
  gravar('cc-tema-empresa', daEmpresa);
  aplicar();
}

export function temaPessoalAtual(): Tema | null {
  return ehTema(pessoal) ? pessoal : null;
}

aplicar();
