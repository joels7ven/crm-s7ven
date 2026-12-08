# Contratos de webhook

Regra R-61: contratos mudam só de forma **aditiva** (campo novo opcional; nunca remover nem renomear) e são documentados **aqui antes** de entrar em código ou no n8n.

Nenhum contrato publicado ainda. Os primeiros chegam na P1 (entrada do WAHA) e na P3 (outbox de envio para o n8n).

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
