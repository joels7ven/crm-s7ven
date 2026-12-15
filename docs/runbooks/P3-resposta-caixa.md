# Runbook · P3 · Resposta pela caixa

## 10/12/2026 — código pronto (Claude)

### O que entrou
| Arquivo | Conteúdo |
|---|---|
| `20261211010000_p3_resposta_caixa.sql` | Outbox `envios` (chave do app = sem duplicar; reivindicação única = sem envio em dobro), vínculo com o webhook (por id ou pelo texto), resposta pelo celular conta como resposta humana e pausa a IA, `ia_pode_responder`, notas internas com @menção (aviso em `alertas`), origem `vendedor`, tema da empresa e pessoal. |
| `20261211020000_p3_ensaio.sql` | Canal do tipo `simulado` e `ensaio_mensagem_cliente` (admin/gestor criam mensagens de clientes fictícios). |
| `20261211030000_p3_grant_funcoes.sql` | GRANT de `enviar_mensagem`, `reenviar_mensagem`, `criar_nota`, `definir_tema_empresa`, `definir_meu_tema`, `ensaio_mensagem_cliente`. **Só depois do deploy.** |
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

## 10/12/2026 23:39–23:47 UTC — banco do lote P2+P3 aplicado (Claude, conector do Supabase)

Decisão do Joel: ensaio só com conversas simuladas (sem número de teste por enquanto).

### Linha de base antes (23:39)
- usuários 3 · empresas 1 · membros 2 · contatos 22 (md5 `b1d193bb…`) · conversas 22 · mensagens 525 · auditoria 12
- Políticas de leitura: `contatos_ler`, `conversas_ler`, `mensagens_ler` (só admin/gestor). Sem pg_cron e sem pg_net.

### Aplicado
| Versão | Arquivo | Resultado |
|---|---|---|
| 20261210220000 | `p2_calendario_escalas.sql` | ok, versão conciliada |
| 20261210220100 | `p2_distribuicao.sql` | ok, versão conciliada |
| 20261211010000 | `p3_resposta_caixa.sql` | ok, versão conciliada |
| 20261211020000 | `p3_ensaio.sql` | ok, versão conciliada |
| 20261210220200 / 20261211030000 | GRANTs | **NÃO aplicados.** Aguardam o deploy do frontend (R-74) |
| 20261210220300 | `p2_relogio.sql` | **NÃO aplicado.** pg_cron precisa ser ligado antes (Database → Extensions) |

- md5 do `prosrc` das **46 funções** novas igual ao dos arquivos (comparado com o banco de teste montado a partir das migrations).
- Edge function `enviar-mensagem` v1 publicada (`verify_jwt = false`, a função confere a sessão). O pacote leva só a parte de `_shared/waha.ts` que ela usa (`idDoEnvio`).

### Empresa de ensaio (dados fictícios)
- Empresa **Ensaio Chat Closer** (`aeeddd9c-70c7-403c-b8ad-73c4b62cbfc6`), tema S7ven, aberta 24 h, distribuição sem atraso na abertura.
- Membros: s7comunica@gmail.com (admin) e redepopmax@gmail.com (vendedor) — as mesmas contas que já estavam na EP.
- Canal **WhatsApp de ensaio** do tipo `simulado` (`e4a477f4-634f-46cc-abad-dc16957f70f9`): nada sai para o WhatsApp.
- Registro na auditoria (`empresa.criar`).

### Ensaio dentro de transação desfeita
Cliente fictício → atendimento distribuído ao vendedor (versão 1) → `enviar_mensagem` (pendente) → reivindicação (tipo `simulado`, destino `…@c.us`) → concluir (enviado) → `ia_pode_responder` = pausada (`atendimento_humano`) → 2 mensagens na conversa. Tudo desfeito no fim; a EP continuou com 0 atendimentos.

### Linha de base depois (23:47)
- EP: contatos 22 (md5 igual `b1d193bb…`), mensagens 525, atendimentos 0, envios 0. Todas as tabelas de `public` com RLS; nenhuma função executável por `anon`.
- Alertas de segurança: os mesmos da P0/P1, mais um aviso informativo esperado (`distribuicao_ponteiro` sem política: ninguém lê pela API).

### Próximos passos
1. Joel: `git push` + Implantar no Easypanel.
2. Claude: GRANTs (P2 e P3) e conferência como admin e vendedor.
3. Joel: ligar a extensão **pg_cron** (Supabase → Database → Extensions). Claude: aplicar `p2_relogio.sql` (prazo de 5 min e fila).

## 11/12/2026 21:27 UTC — liberação e relógio (Claude)

- Joel: push até `8789ba8` + Implantar; pg_cron 1.6.4 ligado.
- Aplicados e conciliados: `20261210220200_p2_grant_funcoes`, `20261211030000_p3_grant_funcoes`, `20261210220300_p2_relogio`.
- Relógio `p2-processar-prazos` (`* * * * *`) ativo; primeira execução 21:28 UTC com sucesso.
- Conferência como usuário logado, dentro de transação desfeita:
  - vendedor (redepopmax): fica Disponível; vê **0** conversas e **0** mensagens da EP; vê o atendimento do ensaio; envia (pendente); cria nota; troca o próprio tema; **não** consegue simular cliente.
  - admin (s7comunica): ensaio aberto e distribuindo; simula cliente → `em_atendimento`; continua vendo as 38 conversas da EP.
  - relógio manual: 0 alertas, 0 transferências (nada pendente).
- A EP segue sem atendimentos: a distribuição só vale para ela quando a IA passar a encaminhar (P4).

## 11/12/2026 ~22:00 UTC — ajustes do primeiro ensaio do Joel

**1. "#falha" não deixava reenviar.** O reenvio manda o mesmo texto, e o canal simulado falhava toda vez que via "#falha".
- Agora o canal simulado falha só na **primeira tentativa**; o Reenviar passa.
- Novo botão **Editar** na mensagem que falhou (ou foi bloqueada): ela sai da conversa e o texto volta para a caixa de escrita (`descartar_envio`, status `descartado`). Mensagem já enviada não é editável.
- Migration `20261211220000_p3_editar_falha.sql` aplicada e conciliada; md5 de `descartar_envio` e `canal_reivindicar_envio` iguais ao arquivo. Edge function `enviar-mensagem` v2. O GRANT de `descartar_envio` foi junto (só o autor consegue usar; o botão aparece após o deploy).

**2. "Encerramento após 5 minutos" não apareceu.** Conferido no banco: não é falha.
- O atendimento chegou às 21:34:38 e o vendedor respondeu às 21:35:06 (28 s). O prazo de 5 min é para a **primeira resposta**; como houve resposta, não há alerta.
- O relógio rodou todo minuto com sucesso.
- O encerramento por inatividade (cliente sem responder → *Aguardando cliente* → lembrete em 24 h → encerra em 72 h) é da **P5** (escopo v1.1 §4). Hoje nada encerra sozinho.

## 11/12/2026 ~22:15 UTC — ícone do canal (pedido do Joel)

- Escopo v2 §3.9 (canal × origem de aquisição) e §3.10 (ensaio e teste em massa); regra R-17.
- `20261211230000_p3_rede_canal.sql`: `canais.rede` e `conversas.rede` (copiado do canal na criação). Ícone do canal ao lado do horário na lista e no cabeçalho da conversa; o painel de ensaio escolhe entre os canais simulados.
- **Pendente no banco de produção:** a aplicação pediu uma confirmação no conector do Supabase que ficou sem resposta; nada foi alterado. Depois: aplicar, conciliar versão e criar o canal simulado "Instagram de ensaio" na empresa de ensaio.

## 13/12/2026 — ajustes do segundo ensaio do Joel

**"Para onde foi o João?"** Conferido no banco: não se perdeu.
- O painel de ensaio vinha com o telefone fictício fixo (5565990000001), o mesmo usado antes para o "Mário". Mesmo número = mesmo cliente, então o João entrou como uma **segunda conversa do Mário, pelo Instagram** ("Bom dia, tem ração pra cachorro?", 08:31).
- Às 08:31 o vendedor estava disponível só na EP (a disponibilidade é por empresa). A conversa ficou na fila e foi atribuída às 08:36, quando ele abriu a Caixa do ensaio. Nesse intervalo, a gestão não recebia nenhum aviso.

**Correções**
- O painel de ensaio gera um **telefone fictício novo** a cada cliente simulado.
- A caixa de texto abre sempre em **Mensagem ao cliente** (antes abria em Nota interna quando a conversa ainda não estava com o vendedor).
- O vendedor entra na Caixa já no filtro **Minhas**.
- **Fila sem vendedor:** se um cliente esperar mais que o prazo de resposta (5 min) na fila com a loja aberta e ninguém disponível, a gestão recebe um aviso único e pode atribuir na mão pelo filtro "Na fila" (Transferir para um vendedor). Migration `20261213130000_p3_aviso_fila.sql` aplicada e conciliada; md5 de `processar_prazos` igual ao arquivo.

## 15/12/2026 — Caixa final (design aprovado) · ativação (Claude)
- Antes: 10 envios, 1.276 mensagens, 0 atendimentos abertos, 3 crons, última migration 20261214060000.
- Aplicadas `20261215190000_p3_caixa_final.sql` e `20261215190100_p3_grant_caixa_final.sql` (versões conciliadas). md5 de `prosrc` das 12 funções conferido com o arquivo.
- GRANT junto com o banco: o app antigo não chama as funções novas, então liberar antes do Implantar não muda nada para quem está usando.
- `configurar_assinatura`: EP → "Atendimento EP"; Ensaio → "Atendimento Ensaio"; assinatura ligada nas duas.
- Atenção: nenhum membro tem nome no perfil ainda, então a assinatura sai vazia (mensagem sem *Nome:*) até cada um preencher "Nome que o cliente vê" no menu do perfil, ou o admin em Equipe.
- Testes: `p3_caixa_final.sql` (assinatura e eco limpo, nome de exibição, aguardando e retomada, respostas rápidas A/B/sem vínculo/anônimo, editar contato, auditoria) + suíte completa 8/8; vitest 49; lint 0; typecheck; build.

## 15/12/2026 — anexos e áudio pela Caixa (Claude)
- Migration `20261215210000_p3_envio_midia.sql` (envios.tipo/midia_*, `enviar_midia`, entrega e vínculo de mídia, política `midia_enviar` no Storage) e GRANT `20261215210100` aplicados; versões conciliadas; md5 das 4 funções conferido.
- Edge function `enviar-mensagem` v7: sendImage, sendVideo, sendFile e sendVoice com URL assinada de 10 min. Áudio gravado em OGG vai sem conversão; WebM/MP4 (Chrome/Safari) vai com `convert: true`.
- Envio de arquivos pela WAHA exige a versão **Plus**. Sem ela, o envio falha com o aviso "WAHA sem a versão Plus" e o texto continua normal. Loja de ensaio (canal simulado) funciona sem WAHA.
- Depois: 10 envios (todos texto), 1.283 mensagens.
- Testes: `p3_envio_midia.sql` + suíte 9/9; vitest 54; lint 0; typecheck; build; deno check.
