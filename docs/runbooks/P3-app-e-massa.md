# P3 · App instalável, Web Push e teste em massa

Plano: preparar PWA e fila persistente; agendar o ensaio no banco; validar permissões, retomadas e interface; entregar commits no ramo `codex/app-e-massa`. Nenhuma aplicação em produção nesta entrega.

## Arquivos e decisões

- `public/manifest.webmanifest`, `icons/`, `sw.js`, `offline.html`: instalação Chrome/Edge/Android, abertura pela notificação e página sem conexão. Conversas, API e sessão não são armazenadas no cache do service worker.
- `src/lib/push.ts`, `Topo.tsx`: inscrição por aparelho, desinscrição antes de sair, sinal de foco a cada 20 s (validade 40 s). Som continua separado. Com push ativo, a notificação local em segundo plano deixa de competir com o service worker.
- `20261214010000_p3_push.sql`: inscrições próprias com RLS, eventos transacionais, fila por evento/aparelho, reivindicação com `SKIP LOCKED`, lease de dois minutos, token de tentativa e retomada com espera crescente até uma hora. Antes de enviar, confere vínculo ativo, papel e responsável atual. Menção só para o mencionado; alerta para gestão; mensagem e atribuição para o responsável; fila para gestão.
- `enviar-push`: VAPID via `web-push` 3.6.7, limite de 50 entregas por chamada, timeout de 10 s, sem redirecionamentos, endpoints restritos aos provedores conhecidos. 404/410 removem a inscrição. A notificação usa texto genérico para não expor conversas na tela bloqueada.
- `foto-contato` e `AvisosNaTela.tsx`: foto do WhatsApp nos cartões, após conferir sessão e acesso à conversa sob RLS. Consulta somente leitura à WAHA, sem forçar atualização de seu cache, com timeout e iniciais como alternativa. Nada é gravado no banco.
- `20261214020000_p3_ensaio_massa.sql`, `EnsaioMassa.tsx`: 1–50 clientes (padrão 20), 0–120 minutos, canais simulados WhatsApp/Instagram, oito frases, nomes fictícios e telefones não roteáveis únicos. Reutiliza registro de mensagem e distribuição do ensaio individual. O lote usa uma chave idempotente; reabrir a tela recupera o último resumo.
- Limpeza cancela chegadas pendentes e encerra todos os atendimentos abertos, com versão e histórico, sem apagar contatos/mensagens. Recusa empresa com qualquer canal real, mesmo inativo. O worker revalida canais e acesso do criador.
- Resumo: chegaram/total, cancelados, fila, espera média/máxima até a primeira atribuição (inclui espera corrente dos não atribuídos), responsável atual, alertas de atraso, falhas na chegada/resposta e respectivas novas tentativas. Atualiza a cada cinco segundos, inclusive após a chegada do último cliente.

## Ativação pelo Claude após revisão

1. Registrar linha de base: contagens por empresa de canais/contatos/conversas/mensagens/atendimentos/envios, funções/políticas e jobs. Aplicar somente as migrations de estrutura `010000` e `020000`. Sem criar dados de negócio.
2. Gerar um par VAPID em ambiente seguro. Guardar a privada **somente** no secret Supabase `VAPID_PRIVATE_KEY`. Configurar também `VAPID_PUBLIC_KEY`, `VAPID_SUBJECT` (`mailto:` de suporte ou URL HTTPS) e `PUSH_DISPATCH_TOKEN` (aleatório, exclusivo desta função). Não colar valores em SQL versionado, logs ou chat.
3. Publicar `enviar-push` com `verify_jwt=false`: a própria função exige `Authorization: Bearer <PUSH_DISPATCH_TOKEN>`. Chamada de usuário ou sem token recebe 401. Confere disponibilidade de todos os secrets antes de reivindicar. Publicar também `foto-contato`, que usa a sessão do usuário e o secret WAHA já referenciado pelo canal.
4. Publicar frontend com `VITE_VAPID_PUBLIC_KEY` igual à pública da função. O container a expõe em `config.js` como `vapidPublicKey`. HTTPS obrigatório, exceto localhost. Aplicar `20261214030000_p3_grant_push.sql` e `20261214030100_p3_grant_massa.sql` após o deploy (R-74).
5. Aplicar `20261214040000_p3_relogio_ensaio.sql` com pg_cron: `p3-ensaio-massa` executa a cada minuto. Inclusive o modo “de uma vez” inicia no próximo ciclo; nenhuma aba precisa ficar aberta.
6. **Joel: habilitar pg_net**, se ainda não estiver ligado. Criar pelo painel seguro do Vault `push_function_url` (URL HTTPS de `/functions/v1/enviar-push`) e `push_dispatch_token` (mesmo token do secret). Aplicar `20261214050000_p3_relogio_push.sql`. Usa pg_cron → pg_net a cada minuto, atraso normal de **0–60 s**, mais latência do provedor. Sem pg_net/pg_cron a migration não cria o job: executá-la novamente não é necessário; depois das extensões, agendar `select app.push_disparar()` com nome `p3-enviar-push` pelo painel/SQL de ativação. A função já existe.
7. Conferir `cron.job`, histórico dos dois jobs, respostas HTTP do pg_net e contagens/idade das linhas pendentes de `push_outbox`; investigar `falha_401`/`falha_403` (VAPID), 429 (limite) e 5xx. O job de push só exige que a função esteja pronta; não depende de n8n.
8. Registrar linha de base depois, comparar dados de produção, permissões e funções. Para pausar, desagendar os dois jobs; as filas permanecem. Desligar uma inscrição pelo botão remove seus eventos ainda pendentes.

## Garantias e limites

O evento e a fila são gravados na mesma transação; chave única impede reenfileirar o mesmo evento/aparelho. A entrega externa é **pelo menos uma vez**: se o provedor aceitar e a resposta se perder, o worker retenta. IndexedDB guarda IDs vistos pelo service worker, inclusive após reinício; a tag estável evita cartões simultâneos repetidos. Não é possível prometer entrega exatamente uma vez pelo protocolo Web Push. Não se descarta a fila por atingir um limite de tentativas. O aceite do provedor não comprova leitura ou exibição pelo sistema operacional.

Foco é conferido no banco e novamente no service worker. Se o navegador encerrar abruptamente, o último sinal pode continuar válido por até 40 s. Permissões do sistema, economia de bateria e navegador completamente encerrado podem atrasar ou impedir a exibição. Sem conexão, a tela mostra uma página de reconexão; atendimento offline não faz parte desta entrega.

O job processa até 100 chegadas por minuto e retenta falhas até cinco vezes, deixando falhas finais no resumo. Volume maior pode aumentar o atraso previsto. Telefones começam em `000`, não são destinos reais. Sem canal simulado ativo não aparece o painel.

Referências de integração: [API do web-push](https://github.com/web-push-libs/web-push/blob/master/README.md) e [foto do contato na WAHA](https://waha.devlike.pro/docs/how-to/contacts/).

## Roteiro de teste em homologação

1. Em HTTPS, instalar no Chrome/Edge e Android. Abrir, trocar os três temas, verificar ícones, permissão negada e reconexão sem internet.
2. Admin/gestor e dois vendedores, aparelhos distintos: ativar avisos. Em foco recebe apenas cartão/som; minimizar ou fechar a aba recebe push. Conferir mensagem própria, atribuição/transferência, fila, atraso e menção. Clicar abre a empresa/conversa correta.
3. Transferir antes do envio, desativar vínculo, sair da conta e repetir evento: nenhum acesso antigo nem notificação duplicada. Simular 404/410, 500 e resposta perdida no provedor em teste: remoção, retomada e deduplicação.
4. Ensaio: 20 de uma vez, depois 10 ao longo de dois minutos em ambos os canais. Fechar a aba; reabrir e conferir resumo/distribuição/espera. Responder `#falha` e reenviar para conferir métricas de resposta.
5. Limpar, repetir limpeza e aguardar: nenhuma chegada cancelada reaparece. Tentar como vendedor, empresa B, sem vínculo e anônimo; tentar limpar uma empresa com canal real: recusados no banco.

Validação automatizada: `npm run test:db`, `npm test`, `npm run lint` (zero avisos), `npm run typecheck`, `npm run build` e `deno check --node-modules-dir=none` nas cinco edge functions. Resultados finais registrados no relatório de entrega.

## Resultado local · 13/12/2026

- Banco embutido: **6/6** suítes passaram. Runner corrigido para UTF-8 também no Windows; executado pelo usuário comum. O encerramento do PostgreSQL pelo `taskkill` da biblioteca precisou de execução fora do sandbox.
- R-73, como `authenticated`, RLS ativo e timeout de 8 s: inscrições **0,221 ms**, lotes **0,150 ms**, itens **0,177 ms** nas fixtures pequenas. Não é medição de carga de produção.
- Frontend: **44/44** testes em oito arquivos. Inclui supressão por foco, persistência da deduplicação, retomada após falha ao exibir, conta anterior e destino do clique.
- Lint: **0 avisos**. Typecheck, build e `deno check` das cinco edge functions: passaram.
- Build: aviso de tamanho do pacote principal (~557 kB, ~161 kB gzip); não impede o build. Node local 23 gerou avisos de compatibilidade na instalação; CI usa Node 22.
- Pendentes de ativação: deploy das duas funções novas e do app, secrets VAPID/token, Vault, pg_net, GRANTs e relógios. Instalação e recebimento real no Chrome/Edge/Android devem ser conferidos por Joel em homologação. Nenhum banco remoto ou n8n foi alterado.

## Ativação · 13/12/2026 15:25–15:35 UTC (Claude)

- Revisão do ramo `codex/app-e-massa` e junção no `main` (commit de merge). Conflito só em `supabase/config.toml`. No tree juntado: 7/7 suítes de banco, 44 testes do app, lint, typecheck, build e `deno check` das cinco funções.
- Linha de base: EP 1 canal, 43 contatos, 814 mensagens, 0 atendimentos, 0 envios; Ensaio 2 canais, 6 contatos, 16 mensagens, 8 atendimentos, 8 envios; jobs: `p2-processar-prazos`; extensões: pg_cron e Vault (sem pg_net).
- Aplicadas e conciliadas: `20261214010000_p3_push`, `20261214020000_p3_ensaio_massa`, `20261214040000_p3_relogio_ensaio` (job `p3-ensaio-massa`, primeira execução ok). md5 das 14 funções igual ao arquivo.
- Publicadas: `enviar-push` v1 e `foto-contato` v1 (`verify_jwt = false`, cada uma confere o acesso no código).
- Depois: push_outbox vazio (ninguém inscrito); espelho da EP intacto (mesmas contagens; domingo sem mensagens novas).
- **Pendentes:**
  1. Joel: secrets `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`, `PUSH_DISPATCH_TOKEN`; `VITE_VAPID_PUBLIC_KEY` no Easypanel; push + Implantar.
  2. Joel: ligar **pg_net**; criar no Vault `push_function_url` e `push_dispatch_token`.
  3. Claude: GRANTs `20261214030000` e `20261214030100` (depois do deploy) e `20261214050000_p3_relogio_push` (depois do item 2).

## 13/12/2026 17:51 UTC — liberação (Claude)
- Joel: secrets, pg_net 0.20.4, Vault (`push_function_url`, `push_dispatch_token`), push e deploy.
- Aplicadas e conciliadas: `20261214030000_p3_grant_push`, `20261214030100_p3_grant_massa`, `20261214050000_p3_relogio_push` (job `p3-enviar-push` a cada minuto).
- Disparo manual de teste: a função respondeu **401**. O `push_dispatch_token` do Vault tem 43 caracteres e não é o token de 64 gerado pelo PowerShell (provavelmente foi colada a chave privada VAPID). Correção pedida ao Joel: no Vault, trocar `push_dispatch_token` pelo mesmo valor do secret `PUSH_DISPATCH_TOKEN`. Até lá a fila de avisos só acumula (não perde nada).

## 13/12/2026 18:49 UTC — token do disparo só no Vault (Claude)
- O valor do Vault mudou para 87 caracteres e continuava diferente do secret: dois valores copiados à mão sempre podem divergir.
- Mudança: `enviar-push` v2 confere o token pelo banco (`push_token_confere`, migration `20261213190000_p3_push_token_vault.sql`, só `service_role`), comparando com o **mesmo** `push_dispatch_token` do Vault que o pg_net envia. O secret `PUSH_DISPATCH_TOKEN` deixou de ser usado.
- Disparo de teste: passou da conferência do token e parou em **503 "Configuração incompleta"**: falta (ou está com outro nome) algum dos secrets `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`.
- O `push_dispatch_token` atual tem o tamanho da chave pública VAPID (que é pública). Trocar por um valor aleatório: regeração pelo banco bloqueada pelo modo automático; pedido ao Joel.

## 13/12/2026 18:58 UTC — disparo do push funcionando (Claude)
- Joel corrigiu os secrets VAPID e trocou o `push_dispatch_token` no Vault (novo valor, 62 caracteres, não é mais a chave pública).
- `app.push_disparar()` e o cron `p3-enviar-push`: `net._http_response` 200 `{"processados":0}` a cada minuto.
- `push_inscricoes` = 0 e `push_outbox` = 0: falta um aparelho ativar os avisos para o teste de ponta a ponta.

## 14/12/2026 03:40 UTC — tempo real (Claude)
- Teste do Joel (lote de 5, 0 min): os clientes chegaram 56 s depois do clique (relógio do ensaio a cada 1 min) e a lista só apareceu ao atualizar a página.
- Causa da lista: o vendedor só enxerga a conversa depois da atribuição (RLS), então o evento de "conversa nova" não chega para ele; o evento da atribuição chegava (pop-up), mas a conversa não era buscada.
- Migration `20261214060000_p3_tempo_real.sql` (aplicada, versão conciliada, md5 de `ensaio_iniciar` conferido):
  - `ensaio_iniciar` processa na hora os clientes do momento (smoke em transação desfeita: 3 de 3 chegaram no clique);
  - cron `p3-ensaio-massa` passou para `10 seconds`;
  - gatilho `push_outbox_disparar` chama `app.push_disparar()` a cada aviso novo (pg_net, depois do commit); o cron de 1 min fica de reserva.
- Frontend (`Caixa.tsx`, depende de push + Implantar): ao receber uma atribuição de conversa que não está na lista, busca e insere; ao reconectar ou voltar para a aba, recarrega a lista.
- Mensagem real do WhatsApp nunca passou pelo relógio: `waha-entrada` grava e distribui na hora.
