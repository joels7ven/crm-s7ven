# Runbook · P3 · Resposta pela caixa

## 10/12/2026 — código pronto (Claude)

### O que entrou
| Arquivo | Conteúdo |
|---|---|
| `20261211010000_p3_resposta_caixa.sql` | Outbox `envios` (chave do app = sem duplicar; reivindicação única = sem envio em dobro), vínculo com o webhook (por id ou pelo texto), resposta pelo celular conta como resposta humana e pausa a IA, `ia_pode_responder`, notas internas com @menção (aviso em `alertas`), origem `vendedor`, tema da empresa e pessoal. |
| `20261211010100_p3_grant_funcoes.sql` | GRANT de `enviar_mensagem`, `reenviar_mensagem`, `criar_nota`, `definir_tema_empresa`, `definir_meu_tema`. **Só depois do deploy.** |
| `supabase/functions/enviar-mensagem` | Confere a sessão, reivindica o envio, manda à WAHA (`/api/sendText`, 20 s de limite), devolve o resultado. |

Telas: caixa de texto (mensagem ou nota interna com @menção), rascunho guardado por conversa, aviso de bloqueio quando o atendimento muda de dono, balões de envio pendente/falhou com **Reenviar**, avisos de @menção, seletor de tema no topo e tema da empresa em Configurações.

### Decisão técnica
O envio humano vai pela edge function direto à WAHA, e não pelo n8n como dizia o escopo v1.1: um salto a menos, a chave da WAHA já está nos secrets e nada no n8n precisa mudar. Registrado como R-15. O n8n continua com a IA.

### Testes
- `npm run test:db`: 5/5. P3 cobre: clique repetido não duplica; versão antiga e conversa alheia recusadas; só o autor dispara a entrega; segunda reivindicação recusada; webhook antes ou depois da confirmação não duplica; WAHA sem id → vínculo pelo texto; falha → reenvio (2 tentativas); falha por demora que foi entregue → webhook corrige e o reenvio não manda de novo; **pendente do vendedor anterior fica bloqueado após a transferência** e ele não envia mais, mas continua lendo; celular pausa a IA por 2 h e conta como resposta; nota não vira mensagem e menção só para membros da empresa; tema.
- Prova de falha: tirar a conferência de responsável na entrega reprova ("pendente do vendedor anterior é bloqueado").
- `npm test` 36; lint 0 avisos; typecheck; build; `deno check` da função.

## Roteiro de ativação P2+P3 (em teste, com dados fictícios)
1. Linha de base (empresas, membros, contatos, conversas, mensagens, políticas, `cron.job`).
2. Aplicar `p2_calendario_escalas`, `p2_distribuicao`, `p3_resposta_caixa`; conciliar versões; md5 das funções.
3. Publicar a edge function `enviar-mensagem` (Claude, conector).
4. Empresa de teste com canal WAHA de teste (número que não seja o da EP) e dois vendedores de treino.
5. Joel: push + Implantar. Claude: GRANTs (`p2_grant_funcoes`, `p3_grant_funcoes`), smoke como admin, gestor e vendedor.
6. Ensaio: encaminhar conversas fictícias, responder, transferir, falhar e reenviar; depois ligar o relógio (`p2_relogio`).
