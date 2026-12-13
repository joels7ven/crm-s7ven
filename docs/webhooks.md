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

## Edge function `enviar-mensagem` (P3)

Chamada pelo app logado, depois de `enviar_mensagem` gravar o envio. Não recebe texto: só o id.

```
POST /functions/v1/enviar-mensagem   Authorization: Bearer <token do usuário>
{ "envio_id": "<uuid>" }
→ 200 { ok: true, status: "enviado" }          (ou status atual, se já foi reivindicado)
→ 409 { ok: false, erro, motivo }               bloqueado | outro_autor | canal_desativado | sem_destino
→ 502 { ok: false, erro }                       a WAHA recusou ou não respondeu: envio fica "falhou" e pode ser reenviado
```

Para a WAHA: `POST <url_base>/api/sendText` com `X-Api-Key` (secret em `canais.segredo_api_ref`) e
`{ session, chatId, text, linkPreview: true }`. O destino é o telefone (`@c.us`) do contato; sem telefone, o LID.

## RPC `ia_pode_responder` (P3, usada pela IA a partir da P4)

`select public.ia_pode_responder(p_conversa uuid)` com a chave secreta →
`{ "pode": true }` ou `{ "pode": false, "motivo": "atendimento_humano" | "resposta_pelo_celular", "ate"? }`.
A pausa depois de resposta pelo celular dura `empresas.pausa_ia_celular_min` (padrão 120 min).

## Edge function `ia-ferramentas` (P4, chamada pelo n8n)

`POST /functions/v1/ia-ferramentas` com cabeçalho `x-chave-ia: <secret IA_FERRAMENTAS_TOKEN>`.
Corpo comum: `{ "acao", "canal": "<id do canal no Chat Closer>", "chat_id": "<chatId/LID da WAHA>", "telefone": "<dígitos>" }` (um dos dois endereços basta).

| acao | campos extras | resposta |
|---|---|---|
| `situacao` | — | `{ modo, conversa_encontrada, ia_pode_responder, motivo_pausa, loja_aberta, proxima_abertura, feriado, instrucao_para_ia }` |
| `encaminhar` | `resumo: {assunto, produto, quantidade, cidade, urgencia, observacao}`, `prioridade` 0–100 | `{ modo, encaminhado, repetido, situacao: com_vendedor | na_fila | fora_do_horario, vendedor, proxima_abertura, instrucao_para_ia }` |
| `feedback` | `tipo: elogio | reclamacao | critica | sugestao`, `texto`, `contexto` | `{ ok, alerta_id, instrucao_para_ia }` |
| `historico` | — | `{ ok, atendimentos: [{quando, status, vendedor, assunto}] }` |

`instrucao_para_ia` começa com uma palavra-chave (`MODO_LINK`, `ENCAMINHADO_CAIXA`, `ERRO_ENCAMINHAR`, `PAUSADA`, `LIVRE`, `FEEDBACK_REGISTRADO`) seguida do que o agente deve fazer. No modo `link`, `encaminhar` não abre atendimento.
