# Runbook · P0 · Fundação

## 08/12/2026 — esquema base no projeto crm-s7ven (`ckcegbzmskkixwuriyhy`)

Aplicado pelo Claude, via conector do Supabase.

### Linha de base antes (21:59 UTC)
- `auth.users`: 0 · tabelas em `public`: 0 · schema `app`: não existe · gatilhos em `auth.users`: 0
- Projeto vazio, sem migrations registradas.

### Aplicado
| Versão | Arquivo | Resultado |
|---|---|---|
| 20261208220000 | `p0_base_empresas.sql` | ok |
| 20261208221000 | `p0_ajustes_seguranca.sql` | ok |

- No registro de migrations (`supabase_migrations.schema_migrations`), as versões foram ajustadas para bater com os nomes dos arquivos.
- Conferência do md5 de `prosrc` das 7 funções do schema `app` contra o arquivo: **todas iguais**
  (`compartilha_empresa`, `criar_perfil`, `eh_membro`, `eh_plataforma`, `registrar_auditoria`, `tem_papel`, `tocar_atualizado_em`).

### Linha de base depois
- 5 tabelas em `public` (`empresas`, `perfis`, `membros`, `plataforma_usuarios`, `auditoria`), todas com RLS e 1 policy de leitura cada.
- `anon` sem permissão em nenhuma delas; `authenticated` só com `select`.
- Gatilho `criar_perfil_apos_cadastro` em `auth.users`.
- Alertas do Supabase: **segurança 0**. Desempenho: apenas "índice ainda não usado" (normal com o banco vazio).
- `public.rls_auto_enable()` (função que já vem no projeto) deixou de ser executável por `anon`/`authenticated`.

### Testes
- `npm run test:db`: 1/1 arquivo (empresa A, empresa B, sem vínculo, anônimo, plataforma, vínculo desativado, empresa desativada e permissões de tabela).
- Prova de que o teste reprova: abrir a policy de `empresas` ou dar `select` ao `anon` faz o teste falhar.

### Pendente na P0
- Funções de escrita (criar empresa, convidar membro, alterar papel), todas com `REVOKE` até o deploy.
- Login por e-mail com SMTP da Brevo no Supabase Auth.
- Console S7ven mínimo. O primeiro usuário da plataforma (Joel) será cadastrado pelo Claude depois do primeiro login.
