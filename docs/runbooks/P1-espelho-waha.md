# Runbook · P1 · Espelho WAHA

## 09/12/2026 — levantamento (somente leitura)

- WAHA da EP: `https://criadordigital-waha.cowzws.easypanel.host`, versão **2026.10.1**, motor **GOWS**, sessão `session_01m7qw6da52yz3fzgez641dgcy`.
  Fonte: cabeçalhos e corpo das execuções recentes do fluxo *01 - EP AGRO (WAHA)* no n8n. O painel da WAHA pede login e não foi aberto.
- O webhook atual (n8n, `/webhook/epagro-waha`) recebe `message` e `message.any` com o cabeçalho `x-webhook-token`.
- **Dois webhooks na mesma sessão: sim.** A configuração da sessão tem a lista `config.webhooks`, com URL, eventos, `hmac` e `retries` próprios em cada item (documentação da WAHA, página *Events*).
- No GOWS, o cliente chega como **LID** (`…@lid`), e o telefone vem em `_data.Info.SenderAlt`. Nas respostas da loja, `RecipientAlt` vem vazio, então o contato é encontrado pelo LID guardado em `contato_identidades`.
- **Achado de segurança:** o token do webhook está escrito no código do nó *Normalizar WAHA* (fluxo 01) e aparece nas execuções. Ele se soma à chave da Evolution já listada nas pendências. Tarefa do Joel: mover o token para variável ou credencial e trocá-lo junto. O fluxo não foi alterado.

## 09/12/2026 03:07 UTC — banco (Claude, conector do Supabase)

### Linha de base antes
- `auth.users` 3 · empresas 1 · membros 2 (md5 `32ebee3d…`) · convites 4 · auditoria 11
- Tabelas em `public`: 6 · buckets: 0 · tabelas no Realtime: 0

### Aplicado
| Versão | Arquivo | Resultado |
|---|---|---|
| 20261209030000 | `p1_espelho_waha.sql` | ok; versão conciliada no registro; md5 das 8 funções igual ao arquivo |
| 20261209030100 | `p1_midia_realtime.sql` | ok; bucket `midia` privado; `conversas` e `mensagens` no Realtime |
| 20261209030200 | `p1_grant_funcoes.sql` | **NÃO aplicado.** Aguarda o deploy do frontend (R-74) |

### Linha de base depois
- Empresas 1 · membros 2 (md5 igual) · auditoria 11: nada de negócio foi alterado.
- Tabelas em `public`: 12, todas com RLS. `anon` sem permissão nas 6 novas.
- As 7 funções novas de `public` **não** são executáveis por `anon`/`authenticated`. As 4 `canal_*` ficam só para `service_role`.
- Alertas de segurança: os mesmos da P0. Nenhum alerta novo.

### Edge function
- `waha-entrada` v1 publicada pelo Claude (conector), `verify_jwt = false`: a função confere a assinatura HMAC.

### Testes
- `npm run test:db`: 3/3 arquivos. Prova de falha: deixar o vendedor ler `mensagens` reprova o teste.
- `npm test`: 26 testes (normalização da WAHA com o formato real do GOWS e utilitários da caixa).
- `deno check` da edge function ok. Lint, typecheck e build ok.

## Roteiro de ativação (Joel)

Ordem: banco (feito) → edge function (feita) → secrets → frontend → GRANT (Claude) → canal → webhook na WAHA → teste.

1. **Secrets no Supabase** (Edge Functions → Secrets), sem passar os valores pelo chat:
   - `WAHA_EP_API_KEY` = a mesma chave da credencial **API Key Waha EP** do n8n.
   - `WAHA_EP_HMAC` = uma chave nova e aleatória. No PowerShell:
     `[Convert]::ToBase64String((1..32 | ForEach-Object { Get-Random -Maximum 256 }))`
     Guarde-a no gerenciador de senhas, porque ela vai também na WAHA (passo 5).
2. **Push e Implantar** no Easypanel.
3. **Avise o Claude** → ele aplica `p1_grant_funcoes.sql` e confere.
4. **Painel S7ven → EP Agropecuária → Canais → Cadastrar canal WAHA:**
   - Sessão: `session_01m7qw6da52yz3fzgez641dgcy`
   - Endereço: `https://criadordigital-waha.cowzws.easypanel.host`
   - Secrets: `WAHA_EP_HMAC` e `WAHA_EP_API_KEY`
   - Copie a **URL do webhook** que aparece.
5. **WAHA → sessão da EP → configuração → Webhooks → adicionar** (não mexer no webhook do n8n):
   - URL: a do passo 4
   - Eventos: `message.any`, `message.revoked`, `session.status`
   - HMAC key: o valor de `WAHA_EP_HMAC`
   - Retries: exponencial, 3 tentativas
   Salvar a sessão pode reiniciá-la por alguns segundos. Faça fora do expediente da loja.
6. **Teste:** mande "teste espelho" de um celular para o número da loja.
   - No painel S7ven, o canal deve mostrar "Evento há menos de 1 min".
   - Entrando como admin da EP → **Caixa**, a conversa aparece com a mensagem e a resposta do bot.
   - Mande um áudio e uma foto e confira se tocam e abrem na caixa.

## Ativação
_(a preencher)_
### Ativação · 09/12/2026 (Joel + Claude)
- 09:36 (Cuiabá) Joel fez o deploy do frontend; Claude aplicou `p1_grant_funcoes.sql` (versão conciliada). 3 funções do painel liberadas só para `authenticated`.
- 09:41 canal "WhatsApp da loja" cadastrado pelo painel S7ven (`c62ff468-5f6f-40c0-9d62-557ed3b0db2b`). Primeiras tentativas recusadas: nomes de secret colados com caracteres extras. O formulário agora limpa o texto colado.
- Webhook 2 criado na WAHA. Ajustes até funcionar:
  - HMAC vazio no começo (WAHA mandava só `x-webhook-request-id` e `x-webhook-timestamp`); depois valores diferentes entre a WAHA e o secret. Resolvido com um código novo só de 0–9/a–f nos dois lados.
  - Edge function v6: mensagens de erro de assinatura separadas ("ausente" × "não confere"), sem expor valores.
  - Edge function v8: a WAHA da EP manda `media.url` **sem protocolo** (`servidor/api/files/...`); a URL da mídia passou a ser montada a partir do `/api/`.
- 10:02 primeira mensagem real gravada ("teste espelho ração 🚀"): acento e emoji passam no HMAC. Respostas do bot gravadas como `automacao`. Repetições (`message` + `message.any`) detectadas, 0 duplicadas.
- Áudio (10:04) e foto (10:06) do teste gravados, mas sem arquivo (erro da URL sem protocolo, corrigido na v8). Novo teste de mídia pendente.
- Achado no n8n (fluxo 01): áudio sem fala vira texto vazio e a Secretária falha ("input values have 3 keys"), sem resposta ao cliente. Correção proposta ao Joel.

## 13/12/2026 — session.status sem assinatura vira "ignorado" (ok do Joel)
- A WAHA não assina o evento `session.status`. Antes ele era registrado como **erro** de assinatura (401).
- `waha-entrada` v10: `session.status` sem assinatura, da sessão do próprio canal, é registrado como **ignorado** e recebe 200 (a WAHA não repete). O conteúdo não é usado (não muda o status do canal). Qualquer outro evento sem assinatura continua sendo erro.
- Publicada pelo conector às ~13:15 UTC (domingo, pouco movimento: conferir as próximas mensagens do espelho em `canal_eventos`).
