# Chat Closer — Escopo v1.1 e piloto EP Agropecuária

**Versão 1.1 · 08/12/2026 · S7ven** · substitui a v1.0 de 26/11/2026
**Destino no repositório:** `docs/produto/escopo-v1.1.md` (mantido pelo Claude; o Codex não edita)

Nome provisório: **Chat Closer** na interface. CLOZR segue como nome do workflow antigo. A marca final é decidida antes da landing page e das revisões Meta/Google (fase 3).

---

## 0. O que mudou em relação à v1.0

| Tema | v1.0 | v1.1 |
|---|---|---|
| Cliente piloto | "IP Agro" (erro de digitação) | **EP Agropecuária** (Tangará da Serra/MT, fuso America/Cuiaba) |
| Canal do piloto | Evolution API | **WAHA**, que é onde o número da EP já roda. Evolution vira o segundo adaptador. |
| Estrutura de telas | Telas soltas | **Três áreas no mesmo app:** Console S7ven, Painel da empresa, Área do vendedor |
| Encerramento por inatividade | 5 min sem mensagem de ninguém | Depende de **quem mandou a última mensagem** (seção 4) |
| Capacidade | 3 conversas, todas contam | "Aguardando cliente" **não ocupa vaga** |
| Roteamento | Menor carga + rodízio | + **dono do contato (carteira)**, quando apto |
| IA | Responde e encaminha | Tria, **resume para o vendedor**, transcreve áudio, lê imagem/PDF, resolve dúvidas simples |
| Prazos e filas | Fila durável (genérica) | **No banco**: pg_cron + tabelas idempotentes. O n8n só envia e orquestra a IA. |
| CRM | Só atendimento e resultado | **Oportunidade (negócio)** prevista no modelo de dados e entregue na fase 2 |
| LGPD | Não citada | Seção própria |

---

## 1. Como a EP atende hoje (linha de base)

Levantado nos fluxos ativos do n8n em 08/12/2026:

- **01 - EP AGRO (WAHA):** recebe tudo do número da loja e agrupa as mensagens por 20 s. Transcreve áudio, descreve imagem, faz OCR de PDF e rejeita ligações com aviso. Quando alguém da loja responde pelo celular, pausa o bot por 5 min. A "Secretária" (agente v4.5) tria e encaminha.
- **consultores_vendas:** escolhe o vendedor da vez num rodízio fixo de 5 consultores, pula quem está no almoço (seg–sex) e respeita o calendário da loja. **Devolve o link wa.me do celular pessoal do vendedor**, e o cliente sai do número da loja.
- **04 - Atendimentos Agendados:** contatos que chegaram com a loja fechada viram "pendentes". Às 07:05 (seg–sáb) cada um recebe um vendedor, que é avisado no WhatsApp, e a gestão recebe um resumo.
- Follow-up de 5 min pergunta ao cliente se ele clicou no link. O financeiro é um link fixo para outro número.
- **O calendário da loja (expediente + feriados) está copiado em 3 fluxos.**

**O problema que o Chat Closer resolve para a EP:** depois do link, a loja perde a conversa. Não sabe se o cliente foi atendido, quanto o vendedor demorou, se vendeu nem por que perdeu, e o histórico fica no celular de quem pode sair da empresa.

**Riscos encontrados no levantamento:**
- Há chave de API escrita direto no nó **"WA - Alerta de erro"** dos fluxos *01 - EP AGRO (WAHA)* e *consultores_vendas*. Ela deve ir para uma credencial do n8n e ser trocada, pois apareceu no histórico das versões.
- O calendário em 3 lugares é a fonte de erro mais provável. No Chat Closer ele vira uma tabela da empresa.

---

## 2. Fluxo principal (v1.1)

1. **Entrada.** O adaptador do canal (WAHA no piloto) chama uma edge function. Ela valida o token, identifica empresa e canal pelo vínculo cadastrado e grava contato, conversa e mensagem de forma **idempotente** (chave = id externo da mensagem). A mídia vai para o Storage.
2. **Pré-processamento (n8n).** Agrupa as mensagens por 20 s, transcreve áudio, descreve imagem e lê PDF. Grava o texto derivado junto da mensagem original.
3. **IA primeiro.** O agente da empresa responde, tria e decide:
   - dúvida simples (horário, endereço, se trabalha com a marca X) → responde e **não** encaminha;
   - assunto de outra área (financeiro na EP) → orienta conforme a regra da empresa;
   - compra/cotação → **encaminha para a equipe** chamando a função `encaminhar_atendimento` no banco, com o **cartão-resumo** (o que o cliente quer, produto, quantidade, cidade, urgência);
   - loja fechada → informa o retorno previsto (calculado pelo banco) e encaminha com status *fora do expediente*.
4. **Distribuição (banco).** Escolhe o vendedor e reserva a vaga na mesma transação (seção 3). A IA fica pausada nessa conversa.
5. **Atendimento humano** pela caixa do Chat Closer, **no mesmo número da loja**. O envio passa por uma *outbox* no banco. O n8n só entrega ao WAHA e devolve o status.
6. **Conclusão** com resultado comercial (seção 4). A vaga é liberada uma única vez.

**Retomada.** Se o cliente volta ao mesmo assunto, a conversa reabre com o vendedor anterior (se apto), sem nova saudação da IA. Se for um pedido novo, abre-se novo atendimento com o histórico visível. Na dúvida, encaminhar com o contexto em vez de adivinhar.

**Resposta pelo celular.** Se alguém responder pelo app do celular no número da loja (`fromMe` + origem app), a mensagem é gravada como **"resposta pelo celular"**, sem autor identificado, e pausa a IA como hoje. No piloto isso é permitido. Depois, a empresa pode tratar como exceção a ser evitada.

---

## 3. Distribuição, escalas e disponibilidade

**Elegível para receber** = online no app **e** dentro da escala (fuso da empresa) **e** fora do intervalo **e** sem pausa manual **e** abaixo da capacidade.

- **Calendário da empresa** (tabela): expediente por dia da semana, feriados fixos e móveis (Páscoa), fechamentos extras. Função única `status_expediente(empresa, momento)`, usada pela IA, pela distribuição e pelos prazos. Na EP: seg–sex 07:00–18:00, sáb 07:00–12:00, feriados nacionais + 13/05.
- **Escala do vendedor:** dias, entrada, saída, intervalos (almoço) e exceções datadas (folga, férias, cobertura). O almoço não vale no sábado da EP, como hoje.
- **Ordem de escolha:**
  1. **Dono do contato** (carteira), se elegível. A empresa liga ou desliga essa regra.
  2. Vendedor anterior do mesmo assunto (retomada), se elegível.
  3. Menor número de conversas abertas que ocupam vaga; no empate, **rodízio persistente** (o ponteiro só gira com a loja aberta, como hoje).
  4. Ninguém elegível → **fila da empresa**, ordenada por prioridade e pela hora original de chegada.
- **Capacidade:** configurável por empresa e por vendedor (padrão 3). Conversas em *Aguardando cliente* **não ocupam vaga**.
- **Fora do expediente:** a conversa fica na fila com status *fora do expediente*. Na abertura (pg_cron, ex.: 07:05 na EP) a fila é distribuída, cada vendedor vê as suas e a gestão recebe um resumo. É o mesmo comportamento do fluxo 04 de hoje, agora no banco.
- **Primeira resposta humana:** 5 min a partir da atribuição. Sem resposta → alerta à gestão e transferência ao próximo elegível, evitando o mesmo vendedor se houver alternativa. Ninguém com vaga → volta à fila com prioridade, mantendo a espera original. Resposta da IA não conta.
- **Transferência:** atribuição, transferência e liberação são idempotentes e versionadas. O envio só é aceito se a versão da atribuição for a do remetente. O vendedor anterior fica com leitura, vê o novo responsável e mantém o rascunho com aviso de envio bloqueado.

---

## 4. Conclusão e resultado comercial

**Inatividade, decidida pelo autor da última mensagem:**

| Última mensagem | O que acontece |
|---|---|
| Do **cliente**, sem resposta do vendedor | É atraso do vendedor: aviso a ele em 5 min e alerta à gestão em 10 min (configurável). **Não encerra.** |
| Do **vendedor** | Entra sozinha em *Aguardando cliente* (não ocupa vaga). Sem resposta em 24 h (configurável) → lembrete interno de follow-up; em 72 h → encerra com resultado pendente. |
| Cliente responde depois | Volta para *Em atendimento* com o mesmo vendedor. |

Todos os prazos são tarefas no banco (pg_cron), funcionando com o navegador fechado.

**Finalizar atendimento** pede o resultado conforme o modelo da empresa:
- **Produtos (EP):** venda realizada (itens, quantidades, valor) ou não realizada (motivo configurável: preço, sem estoque, marca indisponível, cliente sumiu...).
- **Serviços (ex.: Ithera):** serviço contratado (serviço, valor), avaliação agendada (data) ou sem contratação (motivo).
- Resultado pendente aparece para vendedor e gestão e fica **fora** da taxa de conversão até ser preenchido.

---

## 5. As três áreas do produto

Um único app, um login, menu conforme o papel. **Toda permissão vale no banco (RLS e RPC), não só na tela.**

### 5.1 Console S7ven (papel `plataforma`)
- **Empresas:** lista, status, plano, data de entrada, responsável.
- **Provisionamento:** criar empresa, convidar o primeiro admin, cadastrar canal (WAHA/Evolution), calendário inicial, modelo de resultado.
- **Saúde dos canais:** último evento recebido, falhas de envio, sessão desconectada, webhook com erro. Alerta à S7ven e ao admin da empresa.
- **Agente de IA por empresa:** instruções e versões (com histórico), teste antes de publicar e uso/custo de IA por empresa e por mês.
- **"Entrar como" (suporte):** motivo obrigatório e prazo de 60 min, faixa visível na tela da empresa e registro em auditoria. Sem isso, a S7ven não vê conversas de clientes.
- **Auditoria global** e chaves de recursos por empresa (*feature flags*).

### 5.2 Painel da empresa (papéis `admin` e `gestor`)
- **Monitor ao vivo:** quem está online, em intervalo ou pausado; fila; conversas estourando prazo; botão para assumir ou transferir.
- **Dashboard:** por vendedor, canal e período — volume, mediana da 1ª resposta, atrasos, transferências, conversão, valor vendido, motivos de perda, pendentes. Do número se chega à conversa.
- **Supervisão:** ler qualquer conversa, deixar nota interna (@menção), assumir.
- **Cadastros:** usuários e papéis, escalas, calendário, capacidade, motivos de perda, respostas rápidas, catálogo, regra de carteira.
- **Permissões granulares do gestor:** ver valores, exportar, editar escala, transferir. O admin define.

### 5.3 Área do vendedor (papel `vendedor`)
- **Caixa de entrada:** Minhas, Fila (se a empresa permitir puxar), Aguardando cliente, Finalizadas.
- **Chat:** cartão-resumo da IA no topo, transcrição dos áudios, notas internas, respostas rápidas, botões Transferir e Finalizar, estado da IA separado da disponibilidade.
- **Contato:** nome editável (caneta), carteira, compras.
- **Meu desempenho:** **somente os próprios números**. Opcional por empresa: média da equipe **sem nomes**. Ranking nominal só para a gestão.
- **Proteção da carteira:** vendedor **não exporta** contatos. Telefone mascarado é opção da empresa.

### 5.4 Papéis
| Papel | Escopo |
|---|---|
| `plataforma` | S7ven. Console; dados de clientes só via "Entrar como". |
| `admin` | Tudo da própria empresa, inclusive canais e usuários. |
| `gestor` | Monitor, dashboard, supervisão, transferência; demais itens conforme permissões. |
| `vendedor` | Próprias conversas, fila (se permitido), contatos da empresa sem exportar, próprio desempenho. |

---

## 6. IA por empresa

- Um fluxo-base no n8n por empresa, com contexto já filtrado (empresa, contato, conversa, status do expediente vindo do banco).
- **Regras fixas:** a IA não promete preço, estoque, prazo ou frete sem fonte de dados. Ela nunca cita o vendedor de outro cliente e não repete mensagem já enviada.
- **Ferramentas da IA** (chamadas ao banco via edge function, nunca direto nas tabelas): `encaminhar_atendimento`, `status_expediente`, `registrar_feedback` (elogio/reclamação para a gestão), `buscar_historico_contato`.
- **Cartão-resumo** gravado no atendimento e mostrado ao vendedor.
- **Fase 2:** base de conhecimento por empresa (pgvector) e copiloto do vendedor (sugestão de resposta, resumo na transferência, sugestão do resultado).
- **Medir:** % resolvido pela IA sem humano, tempo até encaminhar e encaminhamentos devolvidos pelo vendedor como "não era para mim".

---

## 7. Arquitetura (padrão S7ven)

- **Frontend:** React/Vite, responsivo desde o início (a tela do vendedor precisa funcionar no celular). Deploy no Easypanel (VPS 62.72.11.159).
- **Supabase (projeto próprio):**
  - Auth: e-mail com link/senha, e-mails pela Brevo (API);
  - Postgres com RLS por empresa;
  - Realtime para caixa e monitor;
  - Storage para mídia, com políticas por empresa;
  - edge functions para webhook de canal, ferramentas da IA e envio;
  - pg_cron para os prazos.
- **n8n:** pré-processamento de mídia, agente de IA e entrega de mensagens (consome a outbox e devolve status). **Nenhuma regra de fila, prazo ou destinatário no n8n.**
- **Contratos de webhook** em `docs/webhooks.md`, somente com mudanças aditivas.
- **Adaptador de canal:** interface única (`receber`, `enviar`, `status`). Ordem: WAHA (piloto), Evolution e, depois, Meta (Cloud API, Messenger, Instagram).

**Dados principais:**
- empresas e configuração;
- usuários, vínculos e papéis;
- calendário e escalas, presença;
- canais e credenciais (referência a secret, nunca o valor);
- contatos e identidades por canal;
- conversas, atendimentos, atribuições (versão) e mensagens (id externo único);
- mídia, outbox de envio, eventos de estado e auditoria;
- resultado, venda e itens, motivos;
- *(fase 2)* oportunidades, pesquisas e recompras.

---

## 8. LGPD e segurança

- A S7ven é **operadora** e cada empresa é **controladora**. Precisa de contrato com cláusula de tratamento de dados (DPA) antes do piloto em produção.
- Retenção configurável por empresa. Pedido do titular para exclusão ou anonimização atendido pelo admin, com registro.
- Segredos só nos secrets do Supabase e nas credenciais do n8n. Nunca em código, nó do n8n, log ou chat.
- Testes de acesso: cliente da empresa A, cliente da empresa B, usuário sem vínculo e anônimo — na API, no Realtime e no Storage.

---

## 9. Piloto EP Agropecuária

### 9.1 Estratégia: espelho primeiro, virada depois
Para não arriscar as vendas da EP, o piloto entra em duas etapas:
1. **Espelho:** o Chat Closer recebe uma cópia de todos os eventos do WAHA (a sessão envia para dois webhooks; confirmar na versão instalada). O fluxo atual continua igual. A EP passa a ter histórico e indicadores de volume e horário sem mudar nada no dia a dia.
2. **Virada:** a IA passa a chamar `encaminhar_atendimento` em vez de mandar o link do vendedor, e os vendedores atendem pela caixa. Há uma chave por empresa, `modo_encaminhamento = link | caixa`, para **voltar ao modelo atual em segundos** se algo falhar.

### 9.2 Partes (modo acelerado)

| Parte | Entrega | Aceite |
|---|---|---|
| **P0 · Fundação** | Repositório, `AGENTS.md`, CI, `docs/produto/regras-v1.md`. Esquema base: empresas, usuários, papéis, auditoria. Login por e-mail (Brevo). Console S7ven mínimo: criar empresa e convidar admin. | CI verde. Testes de RLS A/B/sem vínculo/anônimo passando. S7ven cria a EP e o admin entra. |
| **P1 · Espelho WAHA** | Edge function de entrada, contatos, conversas, mensagens idempotentes, mídia no Storage, caixa **somente leitura** em tempo real, saúde do canal no console. | Mensagem real chega na EP e só na EP. Repetir o mesmo evento não duplica. Áudio e imagem visíveis. Outra empresa não vê nada. |
| **P2 · Escalas e distribuição** | Calendário da empresa, escalas e almoço, presença online, distribuição (carteira → anterior → menor carga + rodízio), fila, fora do expediente com distribuição na abertura, prazo de 5 min, transferência. Testado em ambiente de teste com dados fictícios. | Duas conversas simultâneas respeitam a capacidade. Almoço e offline tiram a elegibilidade. Atraso gera alerta e transferência. Feriado de 13/05 tratado. |
| **P3 · Resposta pela caixa** | Outbox, envio via n8n → WAHA, status de entrega, validação de responsável, bloqueio após transferência, pausa da IA, captura de "resposta pelo celular". | Vendedor anterior é bloqueado após a troca. Falha de envio aparece na tela e pode ser reenviada. Nada é enviado em dobro. |
| **P4 · Virada da IA** | Ferramentas da IA no banco, cartão-resumo, agente EP adaptado (rascunho testado → publicado), chave `modo_encaminhamento`. **Ampliação 13/12 (proposta):** setores Vendas/Financeiro, número do Financeiro como 2º canal na mesma Caixa, assinatura com o nome de quem atende, "Assumir conversa" para gerente e direção (runbook P4). | IA responde antes do repasse. O cartão-resumo aparece. Voltar para `link` restaura o fluxo antigo. |
| **P5 · Conclusão e resultado** | Inatividade por autor da última mensagem, Aguardando cliente, Finalizar com resultado (produtos), motivos de perda, contato editável, compras. **Avaliação pós-atendimento 1–5 com o nome do vendedor (escopo v2 §3.4.1).** | Encerramento libera a vaga uma única vez. Pendente fica fora da conversão. Reabertura mantém o contexto. |
| **P6 · Painéis** | Meu desempenho, dashboard da gestão, monitor ao vivo. | Vendedor não consegue ler números de outro pela API. Todas as consultas abaixo de 8 s no papel de cliente. |

**Ativação em lotes:** P0+P1 (espelho em produção), P2+P3 (em teste com dados fictícios e vendedores da EP treinando), P4 (virada, com a gestão da EP presente), P5+P6.

### 9.3 Fica fora do piloto
Canais Meta e Cloud API, login Google/Facebook, recompra, pesquisa de satisfação, oportunidades/funil, base de conhecimento, copiloto, cobrança e landing page. Essas entregas vão para as fases 2 e 3, como na v1.0.

### 9.4 Métricas de sucesso do piloto (4 semanas após a virada)
- 100% das conversas comerciais com responsável e resultado registrado (pendentes < 10%).
- Mediana da primeira resposta humana dentro do expediente ≤ 5 min.
- Zero mensagem perdida ou duplicada nos registros.
- Gestão da EP consegue responder "quanto vendemos pelo WhatsApp e por que perdemos" sem perguntar a ninguém.

---

## 10. Fases seguintes

2. **Relacionamento:** oportunidades/funil, pesquisa 1–5 ligada ao vendedor, recompra manual, base de conhecimento, copiloto, adaptador Evolution.
3. **Onboarding autônomo:** login Google, canais Meta (Embedded Signup / Cloud API, Messenger, Instagram) com App Review, landing page, cobrança por usuário + canal + consumo de IA, marca final.
   - **Antecipado (pedido do Joel, 15/12/2026):** landing page, planos e cobrança pelo Mercado Pago da S7ven entram logo após a validação da EP em produção, antes dos canais Meta. Detalhes em escopo v2 §3.12.

---

## 11. Decisões (fechadas em 08/12/2026 pelo Joel)

| # | Decisão | Resultado |
|---|---|---|
| D1 | Onde os vendedores da EP atendem | **Na caixa do Chat Closer, no número oficial da loja** (o número já divulgado). O link para o celular pessoal deixa de existir na virada. |
| D2 | Financeiro no piloto | **Continua com o número próprio do financeiro** (link fixo). |
| D3 | Capacidade | **3 conversas por vendedor.** Aguardando cliente não conta. |
| D4 | O que o vendedor vê | **Só os próprios números + média da equipe sem nomes.** |
| D5 | Carteira | **Ligada.** O dono do contato é o vendedor que fechar a primeira venda com ele. |
| D6 | Onde os vendedores trabalham | **Computador** no piloto. Versão para celular planejada desde já (seção 12). |
| D7 | Chave de API escrita nos nós do n8n | Mover para credencial e **trocar a chave** antes da P1 (tarefa do Joel). |

## 12. Acrescentado após as decisões

### 12.1 Chat interno da equipe
Pedido do Joel: um canal interno para o vendedor falar com o **gerente/gestor** e com o **financeiro** sem sair do sistema.
- **No piloto (P3):** nota interna dentro da conversa do cliente, com **@menção** ao gestor, que recebe aviso. Cobre o caso mais comum: "gestor, posso dar esse desconto para este cliente?".
- **Fase 2:** chat interno completo. Conversas diretas entre membros, canais por setor (Gestão, Financeiro) e opção de **anexar uma conversa de cliente** ao pedido interno. O financeiro ganha usuário com papel próprio (`financeiro`), que vê só o que é encaminhado a ele.
- Regra: mensagem interna **nunca** sai para o cliente. Ela fica em tabela própria, com RLS por empresa e por participante.

### 12.2 Vendedor no celular
O piloto é no computador. O desenho já considera o celular:
- **P3 em diante:** a área do vendedor é responsiva e funciona como **PWA** (instalável pelo navegador, com ícone na tela), com **notificação push** de conversa nova e de @menção.
- **Disponibilidade no celular.** Estar logado no celular não basta para receber fila. O vendedor escolhe um de dois modos:
  - **Disponível:** recebe fila normalmente, como no computador.
  - **Externo / só meus clientes:** não recebe fila geral. Recebe apenas conversas de **clientes da própria carteira** e as que já estavam com ele. Ideal para atendimento externo.
- **Fase 3:** app Android/iOS publicado nas lojas. O caminho preferido é empacotar o mesmo app web (Capacitor), sem reescrever. A decisão final fica para quando o piloto estiver estável.
- O celular segue as mesmas regras de prazo e capacidade. A primeira resposta pelo celular conta igual.
