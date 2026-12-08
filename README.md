# Chat Closer (crm-s7ven)

SaaS de atendimento e vendas multiempresa da S7ven: WhatsApp e outros canais numa caixa de entrada para a equipe vender, com IA por empresa.

- Escopo: `docs/produto/escopo-v1.1.md`
- Regras do produto: `docs/produto/regras-v1.md`
- Forma de trabalho (Claude + Codex): `AGENTS.md`

## Rodar localmente
```bash
npm ci
cp .env.example .env.local   # preencha a chave publicável do Supabase
npm run dev
```

## Verificações (as mesmas do CI)
```bash
npm run lint && npm run typecheck && npm test && npm run test:db && npm run build
```
