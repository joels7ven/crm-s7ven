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

---

## 09/12/2026 — P0 parte 2: convites, funções de escrita, painel S7ven e equipe

### Aplicado pelo Claude (antes do deploy)
| Versão | Arquivo | Resultado |
|---|---|---|
| 20261209000000 | `p0_convites_funcoes.sql` | ok. Versão conciliada no registro de migrations; md5 das 8 funções igual ao arquivo |
| 20261209000100 | `p0_grant_funcoes.sql` | **NÃO aplicado.** Aguarda o deploy do frontend (R-74) |

- Antes: 0 usuários, 5 tabelas. Depois: + `convites`; 6 funções públicas **sem** permissão de execução, conferido com `has_function_privilege`.
- Alertas de segurança do Supabase: 0.
- `npm run test:db`: 2/2 arquivos. Prova de falha: tirar a checagem de permissão de `convidar_membro` faz o teste reprovar.

### Roteiro de ativação (Joel)
Ordem: banco (feito) → edge function → frontend → GRANT (Claude) → teste.

1. **Endereço do app.** Defina o domínio no Easypanel (ex.: `https://crm.s7vn.com.br`). Abaixo ele aparece como `<URL_DO_APP>`.
2. **Supabase → Authentication → URL Configuration**
   - Site URL: `<URL_DO_APP>`
   - Redirect URLs: `<URL_DO_APP>/definir-senha` e `http://localhost:5173/definir-senha`
3. **Supabase → Edge Functions → Secrets:** criar `SITE_URL` = `<URL_DO_APP>` (sem barra no fim).
4. **Deploy da edge function** (PowerShell, na pasta do projeto):
   ```powershell
   npx supabase login
   npx supabase functions deploy enviar-convite --project-ref ckcegbzmskkixwuriyhy
   ```
   O `supabase/config.toml` já deixa `verify_jwt = false`, porque a função confere o usuário no código (chaves novas).
5. **Easypanel:** app novo a partir do GitHub `joels7ven/crm-s7ven`, branch `main`, build por **Dockerfile**, porta 80. Build args (são públicos, não são segredos):
   - `VITE_SUPABASE_URL=https://ckcegbzmskkixwuriyhy.supabase.co`
   - `VITE_SUPABASE_PUBLISHABLE_KEY=` a chave publicável (`sb_publishable_…`) que aparece em Supabase → Settings → API Keys
6. **Seu usuário:** Supabase → Authentication → Users → *Add user* → *Create new user*, com seu e-mail, uma senha e "Auto Confirm User" marcado. Avise o Claude.
7. **Claude:** cadastra seu usuário em `plataforma_usuarios`, aplica `p0_grant_funcoes.sql` e registra aqui.
8. **Teste:** entrar → "Abrir o painel S7ven" → criar **EP Agropecuária** (fuso Cuiabá) → convidar um e-mail seu de teste como Administrador → abrir o e-mail → definir a senha → ver a empresa e a tela Equipe.

### Ativação · 09/12/2026 01:54 UTC (Joel + Claude)
- Joel: passos 1 a 7 concluídos (push, URL do app, Redirect URLs, secret `SITE_URL`, deploy de `enviar-convite`, app no Easypanel por Dockerfile, usuário criado).
  - No Easypanel, a fonte precisou ser a aba **Git** (`https://github.com/joels7ven/crm-s7ven.git`, branch `main`). As variáveis usam o prefixo `VITE_`, não `NEXT_PUBLIC_`.
- Claude: `djjoel07@gmail.com` cadastrado em `plataforma_usuarios`, com registro na auditoria (`plataforma.adicionar`).
- Claude: `20261209000100_p0_grant_funcoes.sql` aplicado; versão conciliada no registro de migrations.
- Ensaio desfeito (`DO … RAISE EXCEPTION`), como Joel: criar empresa + convidar → empresas visíveis=1, convites=1, **257 ms**; anônimo bloqueado. Depois do ensaio: 0 empresas e 0 convites (nada ficou gravado).
- Depois: 6 funções liberadas para `authenticated`, 0 para `anon`.
- Alertas de segurança: os 6 avisos "SECURITY DEFINER executável por usuário logado" são **intencionais**, porque cada função confere admin/plataforma por dentro e há teste para isso. Fica pendente "Leaked password protection", opção do Auth disponível no plano Pro.

### Correções após o primeiro teste · 09/12/2026
- **Tela em branco:** o Easypanel não repassa as variáveis como build args. Agora o container gera `/config.js` ao subir (`docker/40-config-runtime.sh`).
- **Edge function ausente:** o deploy pelo PowerShell não aconteceu. O Claude publicou `enviar-convite` pelo conector do Supabase (v1 e depois v2). **Daqui em diante, o Claude publica as edge functions pelo conector** e confere que estão no ar.
- **Link do convite gasto pelo Gmail (`otp_expired`)** e redirecionado para um domínio sem DNS (`crm.s7vn.com.br`).
  - O e-mail passa a apontar para `/definir-senha?token_hash=…&type=…` e o app só valida no botão **Continuar**.
  - Os modelos em português estão em `docs/emails/README.md`.
- **Reenvio de convite:** `20261209010000_p0_situacao_usuario.sql`, uma função exclusiva da chave secreta.
  - Se a conta existe mas ainda não tem nenhum acesso, o reenvio manda o link de criar senha.
  - O Supabase grava uma senha aleatória no convite, por isso o critério é "não ter acesso", e não "não ter senha".
  - md5 conferido em produção.

### P0 concluída · 08/12/2026 22:51 (Cuiabá)
- Teste de ponta a ponta pelo app em produção:
  - empresa **EP Agropecuária** criada pelo painel S7ven;
  - admin `s7comunica@gmail.com` aceito às 22:33;
  - vendedor `redepopmax@gmail.com` aceito às 22:51, com e-mail em português mostrando empresa e papel.
- Convites cancelados pelo admin funcionaram (2 com e-mail digitado errado).
- O convite para o e-mail errado `redepopmix@gmail.com` criou uma conta sem acesso no Auth. Pode ser apagada em Supabase → Authentication → Users; não tem acesso a nada.
- Modelos de e-mail (6) aplicados no Supabase a partir de `docs/emails/`.
