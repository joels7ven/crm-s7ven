// Ícone do canal da conversa (R-17). WhatsApp, Instagram, Messenger e site usam as imagens enviadas pelo Joel
// (public/canais/*.webp, 96 px, fundo transparente); e-mail e telefone usam desenho próprio. O nome aparece ao passar o mouse.
export type Rede = 'whatsapp' | 'instagram' | 'messenger' | 'site' | 'email' | 'telefone';

export const REDES: Record<Rede, { nome: string; cor: string }> = {
  whatsapp: { nome: 'WhatsApp', cor: '#25D366' },
  instagram: { nome: 'Instagram Direct', cor: '#E1306C' },
  messenger: { nome: 'Messenger', cor: '#0084FF' },
  site: { nome: 'Chat do site', cor: '#6366F1' },
  email: { nome: 'E-mail', cor: '#64748B' },
  telefone: { nome: 'Telefone', cor: '#F59E0B' },
};

export function ehRede(v: unknown): v is Rede {
  return typeof v === 'string' && v in REDES;
}

const DESENHOS: Record<Rede, string> = {
  // balão de conversa
  whatsapp: 'M12 4.5c-4.4 0-8 3-8 6.8 0 2 1 3.8 2.6 5L6 19.5l3.6-1.7c.8.2 1.6.3 2.4.3 4.4 0 8-3 8-6.8s-3.6-6.8-8-6.8z',
  // câmera
  instagram: 'M8.5 6.5 9.6 5h4.8l1.1 1.5H18a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8.5a2 2 0 0 1 2-2h2.5zM12 9.3a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8z',
  // balão redondo com três pontos
  messenger: 'M12 4c-4.4 0-8 3.2-8 7.2 0 2.2 1.1 4.2 2.9 5.5V20l2.7-1.5c.8.2 1.6.3 2.4.3 4.4 0 8-3.2 8-7.2S16.4 4 12 4zM8.5 12.3a1.1 1.1 0 1 1 0-2.2 1.1 1.1 0 0 1 0 2.2zm3.5 0a1.1 1.1 0 1 1 0-2.2 1.1 1.1 0 0 1 0 2.2zm3.5 0a1.1 1.1 0 1 1 0-2.2 1.1 1.1 0 0 1 0 2.2z',
  // globo
  site: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zm5.9 7h-2.6a13 13 0 0 0-1.1-4.6A6 6 0 0 1 17.9 11zM12 6.1c.7 1 1.2 2.7 1.3 4.9h-2.6c.1-2.2.6-3.9 1.3-4.9zM9.8 6.4A13 13 0 0 0 8.7 11H6.1a6 6 0 0 1 3.7-4.6zM6.1 13h2.6c.1 1.8.5 3.4 1.1 4.6A6 6 0 0 1 6.1 13zm5.9 4.9c-.7-1-1.2-2.7-1.3-4.9h2.6c-.1 2.2-.6 3.9-1.3 4.9zm2.2-.3c.6-1.2 1-2.8 1.1-4.6h2.6a6 6 0 0 1-3.7 4.6z',
  // envelope
  email: 'M5 6h14a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1zm.8 2v.3l6.2 4.2 6.2-4.2V8L12 12.1 5.8 8z',
  // fone
  telefone: 'M8.2 4.5 10 8.3 8.6 9.7a10 10 0 0 0 5.7 5.7l1.4-1.4 3.8 1.8-.6 3a1.5 1.5 0 0 1-1.6 1.2C10.8 19.6 4.4 13.2 3.8 6.7a1.5 1.5 0 0 1 1.2-1.6l3.2-.6z',
};

const IMAGENS: Partial<Record<Rede, string>> = {
  whatsapp: '/canais/whatsapp.webp',
  instagram: '/canais/instagram.webp',
  messenger: '/canais/messenger.webp',
  site: '/canais/site.webp',
};

/** Ícone do canal em tamanho fixo, para alinhar na lista. */
export function IconeRede({ rede, tamanho = 18, comNome = false }: { rede: string | null | undefined; tamanho?: number; comNome?: boolean }) {
  const r: Rede = ehRede(rede) ? rede : 'whatsapp';
  const { nome, cor } = REDES[r];
  return (
    <span className="icone-rede" title={nome}>
      {IMAGENS[r] ? (
        <img src={IMAGENS[r]} width={tamanho} height={tamanho} alt={nome} draggable={false} />
      ) : (
        <svg width={tamanho} height={tamanho} viewBox="0 0 24 24" role="img" aria-label={nome}>
          <circle cx="12" cy="12" r="12" fill={cor} />
          <g transform="translate(3.6 3.6) scale(0.7)"><path d={DESENHOS[r]} fill="#fff" fillRule="evenodd" /></g>
        </svg>
      )}
      {comNome && <span className="discreto">{nome}</span>}
    </span>
  );
}
