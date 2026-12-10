# Contratos de webhook

Regra R-61: contratos mudam só de forma **aditiva** (campo novo opcional; nunca remover nem renomear) e são documentados **aqui antes** de entrar em código ou no n8n.

Contratos publicados: `waha-entrada` (P1). O próximo é a outbox de envio para o n8n (P3).

### `waha-entrada` · versão 1 · desde 2026-12-09
- **Origem → destino:** WAHA (sessão do canal) → edge function `waha-entrada` do Supabase. É um **segundo** webhook na sessão; o webhook do n8n continua igual.
- **URL/caminho:** `https://ckcegbzmskkixwuriyhy.supabase.co/functions/v1/waha-entrada?canal=<id do canal>` (o painel S7ven mostra a URL pronta).
- **Eventos assinados:** `message.any`, `message.revoked`, `session.status`. Outros eventos são aceitos e registrados como ignorados. `message` também é aceito, mas não deve ser assinado junto (é o mesmo conteúdo de `message.any`).
- **Autenticação:** HMAC da própria WAHA (`hmac.key` no webhook). A função confere `X-Webhook-Hmac` (SHA-512, hexadecimal, sobre o corpo exato) com o secret do Supabase cujo **nome** está em `canais.segredo_hmac_ref` (R-12). Também confere `session` = sessão do canal. A empresa vem do canal (R-10).
- **Idempotência:** `payload.id` da mensagem → chave única `(canal_id, id_externo)` em `mensagens` (R-11). Reenvio e retentativa não duplicam.
- **Respostas:** 200 gravado/repetido/ignorado · 401 assinatura inválida · 403 sessão diferente · 404 canal inexistente · 500 falha ao gravar (a WAHA tenta de novo).
- **Mídia:** se `payload.hasMedia`, a função baixa `payload.media.url` pela URL pública do canal (`canais.url_base` + caminho `/api/...`), com `X-Api-Key` do secret em `canais.segredo_api_ref`, e guarda no bucket privado `midia/<empresa>/<conversa>/<mensagem>.<ext>` (limite 25 MB).
- **Corpo (campos usados, motor GOWS):**
```json
{
  "id": "evt_…", "event": "message.any", "session": "<sessão do canal>",
  "payload": {
    "id": "false_<chat>_<ID>", "timestamp": 1796782036, "from": "…@lid", "to": "…", "fromMe": false,
    "source": "app | api", "body": "texto", "hasMedia": false,
    "media": { "url": "…/api/files/…", "mimetype": "audio/ogg", "filename": null },
    "_data": { "Info": { "Chat": "…@lid", "SenderAlt": "<telefone>@s.whatsapp.net", "RecipientAlt": "", "PushName": "Nome", "MediaType": "ptt", "IsGroup": false } }
  }
}
```
- **Classificação:** `fromMe=false` → cliente; `fromMe=true` e `source=app` → resposta pelo celular (R-14); `fromMe=true` e `source=api` → automação (bot do n8n). Grupos, status e canais (newsletter) são ignorados.
- **Histórico de mudanças:** v1 (09/12/2026) — criação.

## Modelo de registro

### `<nome-do-evento>` · versão 1 · desde AAAA-MM-DD
- **Origem → destino:**
- **URL/caminho:**
- **Autenticação:** cabeçalho com token guardado em secret (nunca no corpo)
- **Idempotência:** campo usado como chave única
- **Corpo:**
```json
{}
```
- **Histórico de mudanças:**

## RPC `encaminhar_atendimento` (P2, usada pela IA a partir da P4)

Chamada com a chave secreta (`service_role`). Idempotente: chamar de novo para a mesma conversa devolve o atendimento aberto e só atualiza o resumo.

```
select public.encaminhar_atendimento(
  p_conversa   uuid,         -- conversas.id
  p_resumo     jsonb,        -- cartão-resumo da IA (opcional)
  p_prioridade integer = 0,  -- 0 a 100
  p_momento    timestamptz = now()
) → { "atendimento_id", "repetido", "status", "responsavel_id", "versao" }
```

`status`: `em_atendimento` (já tem vendedor), `fila` ou `fora_expediente`. O n8n não decide vendedor nem prazo (R-34).
