// Papéis de empresa (R-02). O papel `plataforma` é global e fica fora daqui (R-03).
export const PAPEIS = ['admin', 'gestor', 'vendedor', 'financeiro'] as const;
export type Papel = (typeof PAPEIS)[number];

export const ROTULO_PAPEL: Record<Papel, string> = {
  admin: 'Administrador',
  gestor: 'Gestor',
  vendedor: 'Vendedor',
  financeiro: 'Financeiro',
};

export function ehPapel(valor: unknown): valor is Papel {
  return typeof valor === 'string' && (PAPEIS as readonly string[]).includes(valor);
}

/** R-40: números nominais de outros vendedores só para gestor e admin. A regra real vale no banco. */
export function podeVerDesempenhoDaEquipe(papel: Papel): boolean {
  return papel === 'admin' || papel === 'gestor';
}

/** Área inicial de cada papel depois do login. */
export function areaInicial(papel: Papel): '/painel' | '/caixa' | '/interno' {
  if (papel === 'admin' || papel === 'gestor') return '/painel';
  if (papel === 'financeiro') return '/interno';
  return '/caixa';
}
