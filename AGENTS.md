# AGENTS.md — Chat Closer (crm-s7ven)

Regras de trabalho para o Claude e o Codex. Leia este arquivo, `docs/produto/regras-v1.md` e o escopo antes de qualquer mudança.

## Papéis
- O Claude mantém `docs/produto/regras-*.md` e `docs/produto/escopo-*.md`. O Codex **nunca** edita, restaura ou sobrescreve esses arquivos.
- O Codex e o Claude escrevem código. O Joel faz push, deploy e testes no app.
- Sempre `git pull` antes de começar. Confira `git status` e `git log`, e termine o que estiver pela metade antes de seguir.
- Commits pequenos, com mensagem em português citando a parte (P0, P1...) e as regras envolvidas (R-xx).

## Modo acelerado
- Coloque um plano curto no relatório. Pare só por decisão de produto que as regras não cobrem, e sempre com uma recomendação.
- Uma parada por parte: relatório curto, testes, lint (limite fixo de avisos), typecheck, build e CI verdes.
- Correções urgentes vão numa branch criada a partir de `origin/main`, separada do trabalho em andamento.

## Comandos
```bash
npm ci
npm run lint        # limite fixo de avisos (ver package.json)
npm run typecheck
npm test            # testes do frontend (Vitest)
npm run test:db     # migrations + testes de RLS em PostgreSQL embutido
npm run build
```

## Banco (Supabase `ckcegbzmskkixwuriyhy`, projeto crm-s7ven, sa-east-1)
- Migrations em `supabase/migrations/`, nome `AAAAMMDDHHMMSS_descricao.sql`, sempre **aditivas**.
- Siga o protocolo de ativação: linha de base antes e depois, registro em `docs/runbooks/`.
- Toda tabela nasce com RLS e com teste em `supabase/tests/` para empresa A, empresa B, sem vínculo e anônimo (R-72).
- RPCs novas nascem com `REVOKE`. O `GRANT` fica com o Claude, depois do deploy (R-74).
- Nunca escrever dados de negócio nem alterar registros existentes. Nunca mexer no n8n.
- Meça as leituras no papel de cliente, com RLS ativo e timeout de 8 s (R-73).
- Nas policies, use `(select auth.uid())`. Em funções, resolva valores uma vez numa variável; não use CTE reavaliada por linha.
- Datas no fuso da empresa (`America/Cuiaba` para a EP), nunca fixo em Brasília.

## Supabase JS
- Nunca guarde `supabase.rpc` numa variável sem `.bind(supabase)`.
- Os builders do PostgREST não têm `.catch`: use `.then(ok, falha)` ou `await` com `try/catch`.
- Use `try/finally` para liberar os estados de carregamento.

## Segurança
- Segredos nunca em código, log, nó do n8n ou chat.
- Dados reais só em `migration-private/`, que fica fora do Git e do Docker.
- Webhooks: só mudanças aditivas, documentadas antes em `docs/webhooks.md`.
- Comandos destrutivos, `push --force` e acesso a bancos antigos exigem aprovação explícita do Joel.

## Estado atual
- **P0 · Fundação: concluída e ativada em 08/12/2026.**
  - Login, painel S7ven, empresas, equipe, convites por e-mail (pt-BR) e auditoria.
  - Edge function `enviar-convite` publicada pelo Claude, pelo conector do Supabase.
- **P1 · Espelho WAHA: código pronto em 09/12/2026, ativação em andamento** (ver `docs/runbooks/P1-espelho-waha.md`).
  - Tabelas `canais`, `contatos`, `contato_identidades`, `conversas`, `mensagens`, `canal_eventos`; bucket privado `midia`.
  - Edge function `waha-entrada` (HMAC por canal). Normalização em `supabase/functions/_shared/waha.ts`, testada pelo Vitest.
  - Caixa espelho somente leitura (`/empresa/:id/caixa`) para admin e gestor; saúde e cadastro de canais no painel S7ven.
  - Vendedor ainda não lê conversas: passa a ler as atribuídas a ele na P2.
- **P2 · Escalas e distribuição: código pronto em 10/12/2026, não aplicado** (ver `docs/runbooks/P2-escalas-distribuicao.md`).
  - `status_expediente` é a única fonte de horário. Distribuição, fila, prazo de 5 min e transferência no banco.
  - Ativação junto com a P3 (lote P2+P3, em teste). GRANT e relógio (pg_cron) ficam em migrations separadas.
- **P3 · Resposta pela caixa: código pronto em 10/12/2026, não aplicado** (ver `docs/runbooks/P3-resposta-caixa.md`).
  - Outbox `envios` + edge function `enviar-mensagem` (direto à WAHA, R-15), bloqueio após transferência, notas internas com @menção, pausa da IA (`ia_pode_responder`).
  - Temas visuais (claro, grafite, s7ven): padrão da empresa + escolha pessoal (R-16).
- P2+P3 ativadas em 11/12/2026 (ensaio com canal simulado). Ajustes de ensaio, ícones de canal e avisos na tela em 13/12.
- **P4 · Virada da IA: banco e edge function `ia-ferramentas` prontos; mudanças no n8n aguardam o ok do Joel** (`docs/runbooks/P4-virada-ia.md`).
- Codex (ramo `codex/app-e-massa`): app instalável + Web Push e botão Teste em massa.
- **Deploy de edge functions:** o Claude publica pelo conector do Supabase e confere que a função está no ar. O código fica em `supabase/functions/`.
