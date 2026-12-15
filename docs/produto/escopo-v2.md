# Chat Closer — Escopo v2.0 · Visão do produto completo

**Versão 2.0 · 10/12/2026 · S7ven** · complementa a v1.1 (o piloto da EP continua regido por `escopo-v1.1.md` e `regras-v1.md`)
**Mantido pelo Claude; o Codex não edita.**

---

## 1. A promessa

**Um sistema para a empresa de time pequeno vender, atender e entregar com autonomia.**

- **Primeira camada: IA.** Ela atende, tira dúvidas, organiza, agenda, orça e, quando o nicho permite, vende.
- **Segunda camada: o time.** Entra quando faz diferença: confirmar, negociar, executar, entregar.
- **O dono enxerga tudo:** do anúncio que trouxe o cliente até a entrega e a recompra.

**Princípio de construção:** o Chat Closer é o **centro que conecta**, não o sistema que substitui tudo.

| O Chat Closer constrói | O Chat Closer integra |
|---|---|
| Conversa (caixa única), CRM, IA de atendimento, distribuição, pedidos, agenda, orçamentos, operação de entrega, painel do dono, agente de marketing | Nota fiscal (emissor parceiro), pagamentos (gateway), conciliação de cartões, ERP (Bling, Tiny/Olist, Omie), contabilidade, plataformas de anúncio |

O dinheiro do cliente final **nunca** passa pela S7ven: só pelo gateway escolhido pela empresa.

---

## 2. Os quatro motores

Em vez de um produto por nicho, o Chat Closer tem **quatro motores**. Cada nicho é uma **combinação de motores + um pacote de nicho** (seção 4).

### 2.1 Motor de Catálogo e Pedido (varejo)
- Catálogo de produtos e serviços com preço, estoque, fotos e variações. Fontes: planilha (atualização de hora em hora), ERP do cliente ou API própria.
- A IA consulta, monta o pedido, **reserva o item** e envia link de pagamento ou Pix (gateway).
- Regra por empresa: *venda direta pela IA* ou *pedido com confirmação humana* (estoque, preço especial, frete).
- Pedido → operação (motor de entrega, seção 3.3).

### 2.2 Motor de Agenda (serviços com horário)
Módulo padrão, com recursos que fazem diferença para quem usa e para o cliente final:
- **Agenda por recurso:** profissional, cadeira, sala, box de oficina, equipamento. Duração por serviço e intervalos.
- **A IA agenda pelo WhatsApp** com os horários reais (sem "vou verificar e te retorno").
- **Página pública de agendamento** (link na bio, no Google e no anúncio).
- **Confirmação ativa:** 24 h e 2 h antes, com botões *Confirmo / Remarcar / Cancelar*.
- **Lista de espera inteligente:** um cancelamento oferece o horário na hora para quem está esperando.
- **Sinal por Pix** (opcional por serviço) para reduzir falta.
- **Remarcação pelo próprio cliente**, por link, dentro das regras da empresa.
- **Ficha antes do atendimento:** anamnese, dados do veículo, fotos do problema.
- **Check-in** por QR ou mensagem ("cheguei"), com aviso ao profissional.
- **Acompanhamento ao vivo:** "seu carro está no elevador", "o banho do seu pet terminou".
- **Retorno e recorrência:** revisão a cada 10.000 km, retorno em 30 dias, vacina anual. O sistema lembra e já oferece o horário.
- Integração com Google Agenda do profissional (sentido único no início).

### 2.2.1 Agendamento feito pela IA (SDR), com sinal por Pix
Objetivo: **a IA faz a pré-conversão sozinha** (qualifica, agenda e cobra o sinal). O vendedor só entra quando agrega: o cliente recusa o sinal, tem uma dúvida que a IA não resolve ou é um caso de alto valor.

Fluxo:
1. O cliente diz que quer agendar. A IA confirma **serviço e cidade/unidade** (pergunta, ou deduz do DDD/endereço e confirma).
2. A IA envia o **link de agendamento daquela unidade**. O link é **pessoal**: leva unidade, contato e conversa, expira (ex.: 24 h) e não serve para outra pessoa.
3. A página (abre em qualquer navegador, com a marca, a razão social e o CNPJ da empresa) mostra **só os horários livres daquela unidade**, por dia, com o profissional ou recurso quando fizer sentido.
4. O cliente escolhe → tela de confirmação: *"Você escolheu quarta, 17/12, às 14:00, em Tangará da Serra. Para confirmar, pague o sinal de R$ [VALOR] pelo Pix."* com a **política de remarcação e devolução** visível e um aceite.
5. **Prosseguir** → o horário fica **segurado por 15 min** e é gerado um **Pix com vencimento** (QR Code + copia e cola) pelo gateway da empresa.
6. O gateway avisa o pagamento → o agendamento fica **confirmado**, a IA manda a confirmação no WhatsApp e o horário entra na agenda da unidade. Sem pagamento em 15 min, o horário volta a ficar livre e a IA pergunta se ele quer tentar outro.
7. Depois: lembretes, **remarcação pelo próprio link** dentro da regra, e devolução do sinal (Pix devolvido pelo gateway) quando a política permitir.

Regras do sistema (não da IA):
- Preço do sinal, política e horários vêm do banco. A IA nunca informa valor ou regra que não esteja cadastrada.
- Um horário nunca é vendido duas vezes: a reserva é garantida no banco (trava por horário e recurso), como no "Culto da Virada".
- Sinal **abatido do valor do serviço** quando a empresa quiser (reduz a resistência: "não é taxa, é parte do pagamento").

### 2.2.2 Empresa com várias unidades (ex.: Ithera, ~30 cidades)
- **Uma caixa só** de atendimento, **uma agenda por unidade** (cada uma com profissionais, salas, horários e feriados municipais próprios).
- A IA identifica a unidade e usa as ferramentas *só daquela unidade*: os horários livres de 14:00 em Tangará não aparecem para quem é de Cuiabá.
- Cidade sem unidade: oferecer a mais próxima ou registrar o interesse (dado útil para expansão).
- Painel por unidade: agendamentos, sinais pagos, faltas, remarcações e conversão, com comparação entre cidades.

### 2.2.3 Quando a IA chama um vendedor
Gatilhos configuráveis:
- o cliente **recusa o sinal** (depois de **uma** explicação breve da IA, sem insistência);
- o cliente **pediu para falar com uma pessoa**;
- dúvida que a IA não resolve com a base de conhecimento;
- lead de alto valor ou caso especial definido pela empresa.

O vendedor recebe uma **tarefa "ligar agora"**: cartão-resumo (o que o cliente quer, cidade, horário pretendido, objeção), prazo para ligar e **registro do resultado** (agendou, não atendeu, sem interesse, retornar em…). Vira indicador: quantos agendamentos a ligação recupera.

Opção por empresa/serviço: **agendar sem sinal** com confirmação obrigatória 24 h antes (sem confirmação, o horário volta para a lista de espera).

### 2.2.4 Cuidados e contraindicações
- **Atrito do pagamento:** parte do público desiste ao ver cobrança (pessoas mais velhas, primeira compra, desconfiança de golpe no WhatsApp). Mitigação: página com marca, razão social, CNPJ e endereço; recebedor do Pix com o nome da empresa; domínio da empresa; sinal abatido; opção sem sinal e a ligação do vendedor como rede de segurança. **Medir** desistência na tela do Pix por unidade.
- **Política clara antes de pagar:** prazo para remarcar, quando devolve, o que acontece na falta. A regra é da empresa e precisa estar escrita e aceita no checkout (consumidor e Código de Defesa do Consumidor). Validar o texto com o jurídico da empresa: a S7ven não define a política.
- **Dados de saúde:** se o serviço envolve saúde, são dados sensíveis pela LGPD. A IA coleta só o necessário para agendar, e a ficha clínica fica fora do chat.
- **Volume e canal:** uma operação de 30 cidades gera volume alto. Para isso, a **API oficial do WhatsApp (Cloud API)** deixa de ser opcional: a WAHA tem risco de bloqueio do número. A aprovação na Meta vira pré-requisito **para esse cliente**, quando ele entrar.
- **A IA não negocia:** desconto, exceção de política ou devolução fora da regra vão sempre para um humano.
- **Faltas não somem:** o sinal reduz, mas não zera. Os lembretes com botão e a lista de espera continuam necessários.

### 2.3 Motor de Orçamento e Proposta (serviços sob medida)
- Coleta guiada pela IA (fotos, medidas, conta de luz, descrição).
- **Orçamento montado pelo time** com modelos e itens do catálogo.
- **Proposta por link:** o cliente vê, tira dúvidas no chat e **aprova com um clique** (registro de aceite).
- **Aprovação de extras durante o serviço** (ex.: oficina encontra outra peça → foto + valor → cliente aprova no WhatsApp).
- Cobrança de entrada ou parcelas via gateway.

### 2.4 Motor de Reserva e Ingresso (capacidade limitada)
- Lugares, vagas, quartos, turmas, ingressos. Reserva com prazo (ex.: 15 min) e pagamento.
- Confirmação, lembrete, check-in por QR e lista de presença.
- *Já existe uma versão disso no "Culto da Virada" (n8n + Supabase), que pode virar base do motor.*

---

## 3. Módulos que atravessam os motores

### 3.1 Atendimento (núcleo, em construção: piloto EP)
Caixa única, CRM, IA como primeira camada, distribuição, prazos, resultado da venda. Canais: WhatsApp (WAHA no piloto; **Cloud API oficial** para escalar), Instagram Direct, Messenger, Telegram.

### 3.2 Base de conhecimento da empresa
Políticas, perguntas frequentes, catálogo e regras do nicho que alimentam a IA. A empresa edita sem depender da S7ven.

### 3.3 Operação: pedidos, separação e entrega
- Fila: *novo → confirmado → separando → pronto → saiu → entregue* (ou *retirado*).
- **App do time no celular (PWA)** com **leitura de código de barras pela câmera** na separação e na conferência.
- Aviso automático ao cliente em cada etapa. Comprovante (foto ou assinatura) na entrega.

### 3.4 Pós-venda e relacionamento
Pesquisa 1–5 ligada a quem atendeu, **recompra prevista** (ex.: a ração acaba em 30 dias, lembrete no dia 25), aniversário, reativação de inativos, cobrança amigável.

#### 3.4.1 Avaliação pós-atendimento (pedido da EP, 13/12/2026)
Quando o atendimento é **encerrado**, a IA manda ao cliente uma pesquisa curta, com o nome de quem atendeu. A nota fica ligada ao atendimento e ao vendedor.

**Mensagens (texto-base, editável por empresa; `{nome}` = cliente, `{vendedor}` = primeiro nome de quem atendeu):**

1. Pergunta:
   > Oi, {nome}! Você foi atendido(a) pelo(a) {vendedor}. Como foi o atendimento? 😊
   >
   > Responda com um número de 1 a 5:
   > 1 · Péssimo
   > 2 · Ruim
   > 3 · Regular
   > 4 · Bom
   > 5 · Excelente
   >
   > Sua opinião nos ajuda a melhorar sempre.
2. Resposta para nota **1, 2 ou 3**:
   > Obrigado por avaliar, {nome}. Sentimos muito que não tenha sido como você esperava. 🙏
   > Se puder, conte o que aconteceu: pode escrever ou mandar um áudio. Vamos ouvir com atenção para melhorar.
3. Resposta para nota **4 ou 5**:
   > Que bom, {nome}! Obrigado pela avaliação. 💚
   > Se quiser, conte o que mais gostou: pode escrever ou mandar um áudio.
4. Depois do comentário (texto ou áudio):
   > Recebido! Muito obrigado por dedicar esse tempo. Estamos à disposição. 😊

*(Ajustes em relação ao exemplo: "neutro" virou "regular", que soa mais natural para o cliente; a pergunta fica numa mensagem só, com a escala em lista; o pedido de áudio vem **depois** da nota e muda de tom conforme a nota; o comentário é opcional também para notas boas, para colher elogios. Revisão do Joel, 13/12: sem "aqui é da empresa" (o cliente já está falando com ela) e sem prometer repassar ao vendedor: a avaliação é da gestão, que decide o que compartilhar.)*

**Regras:**
- Uma pesquisa por atendimento encerrado **com contato real** (não envia quando o encerramento for "sem resposta do cliente", spam, número errado ou conversa só com robô).
- Envia **alguns minutos depois** do encerramento (padrão 10 min, configurável), só **dentro do expediente** da empresa; fora dele, na próxima abertura.
- No máximo **uma pesquisa por cliente a cada 7 dias** (configurável), mesmo com vários atendimentos.
- Aceita a nota escrita como número (1–5), por extenso ("cinco", "ótimo", "ruim") ou emoji de estrela; resposta que não dá para entender recebe **uma** nova pergunta curta; depois disso, a pesquisa fecha sem nota.
- Prazo para responder: 24 h. Depois disso, mensagem do cliente volta a ser atendimento normal.
- O áudio é **transcrito** e guardado junto com a nota (texto e arquivo).
- Nota **1 ou 2** gera **alerta para a gestão** na hora, com a conversa e o comentário.
- Cliente que responder "não quero" / "pare" sai da pesquisa (opt-out guardado no contato).
- Nota e comentário vão para a **gestão** (painel: média, distribuição 1–5, taxa de resposta) e alimentam o **agente de qualidade (3.8)**. O vendedor vê a **média e a quantidade** das próprias notas no **Meu desempenho**; os comentários do cliente ficam só com a gestão, que decide o que compartilhar.

**Quando:** junto com a **P5 · Conclusão e resultado** (precisa do encerramento) e da IA da **P4** (que conduz a conversa). Resultados nos painéis da **P6**.

### 3.5 Marketing e publicidade
- Conexão com Instagram, Facebook, Meta Ads e Google Ads.
- Calendário de conteúdo e agendamento de posts.
- **Agente analista:** lê os resultados diariamente e **sugere** ações (pausar criativo, duplicar variação, ajustar verba). **O gerente aprova, o sistema executa.**
- **Retorno real por anúncio:** anúncios "clique para WhatsApp" trazem a origem na conversa. O Chat Closer liga anúncio → conversa → venda → valor.

### 3.6 Financeiro e fiscal (integrações)
- **Nota fiscal** (NF-e, NFC-e, NFS-e) por emissor parceiro via API, que acompanha a **reforma tributária** (CBS/IBS e novos layouts).
- **Pagamentos** por gateway (Pix, cartão, link). **Conciliação de cartões** (Rede, Getnet, Itaú, PagBank…) por conciliador ou API dos adquirentes, em fase posterior.
- Contas a receber ligadas a pedido, orçamento ou agendamento. Contas a pagar e contabilidade ficam no ERP ou com o contador.

### 3.7 Painel do dono e inteligência
Funil completo (anúncio → conversa → atendimento → pedido/agenda → pagamento → entrega → recompra), por canal, vendedor e período. Um agente que responde em linguagem simples: *"quanto vendemos pelo WhatsApp esta semana e por que perdemos?"*.

### 3.8 Agente de qualidade e performance dos closers (análise diária)
Objetivo: a gestão saber **todo dia** como cada closer atendeu, onde errou e o que deu certo, para criar e manter **uma metodologia de atendimento** que todos seguem. A IA cuida do primeiro atendimento até o agendamento; este agente avalia a parte humana.

**Como funciona:**
1. Todo dia, depois do expediente (agendado no banco), o agente lê os atendimentos do dia: conversas no WhatsApp, notas internas, resultado registrado e, quando houver, a **transcrição das ligações**.
2. Avalia cada atendimento contra a **metodologia da empresa**, um roteiro de pontos que a gestão define e edita. Exemplos:
   - respondeu dentro do prazo;
   - se apresentou e chamou o cliente pelo nome;
   - entendeu a necessidade antes de falar de preço;
   - tratou a objeção do sinal;
   - propôs o próximo passo com data;
   - registrou o resultado.
3. Grava a **análise diária** e alimenta o painel.

**O painel do dia:**
- **Números:** atendimentos, agendamentos realizados e perdidos, sinais pagos, vendas, tempo da primeira resposta, conversas sem resultado, motivos de perda. Por unidade e por closer.
- **Abaixo, a análise por closer** (nada genérico):
  - nota em cada ponto do roteiro;
  - 2–3 acertos e 2–3 falhas, cada um com **o trecho da conversa e o link para abri-la**;
  - uma recomendação prática para o dia seguinte.
- **Padrões da equipe:** objeções que mais derrubam agendamentos, o que os melhores closers fazem diferente, sugestões para atualizar a metodologia e as respostas rápidas.
- **Resumo semanal**, com a evolução de cada closer.

**Ligações:**
- As chamadas de voz do WhatsApp não podem ser gravadas pelo sistema. Para analisar ligações, o closer liga **pelo próprio Chat Closer**, por uma integração com **telefonia VoIP com gravação e API**, o tipo de serviço que provedores brasileiros e internacionais oferecem.
- Com o clique para ligar na ficha do cliente, a ligação sai pelo número da empresa, é gravada, transcrita (o mesmo serviço que hoje transcreve os áudios) e entra na análise do dia, junto com a conversa escrita.
- Vale para os casos de "ligar agora" (seção 2.2.3) e para qualquer closer que fecha por telefone.

**Regras e cuidados:**
- **Visibilidade (R-40):** o closer vê **a própria análise** e a média da equipe sem nomes. A análise nominal de todos fica só com a gestão.
- **A gestão valida:** a IA pode errar ao avaliar, por isso cada ponto tem o trecho que o justifica. A análise orienta o treinamento, não substitui o gestor, e não deve virar punição automática.
- **Transparência com o time:** os closers sabem que as conversas e ligações são analisadas e conhecem o roteiro.
- **Ligações gravadas:** aviso de gravação ao cliente no início da chamada e retenção configurável (LGPD).
- **Custo de IA controlado:** uma análise por atendimento por dia, sobre o resumo e os trechos relevantes, com o custo visível por empresa.

---

### 3.9 Origem do cliente: canal e aquisição (pedido do Joel, 11/12/2026)
Dois dados diferentes, guardados separados para não misturar métrica:

| | O que responde | Exemplos | Onde fica |
|---|---|---|---|
| **Canal** | *Por onde* o cliente fala com a empresa | WhatsApp, Instagram Direct, Messenger, chat do site, e-mail, telefone | Em cada conversa (vem do canal cadastrado) |
| **Origem de aquisição** | *O que trouxe* o cliente | Anúncio Meta (clique para WhatsApp/Direct), Google Ads, site, link de campanha, indicação, orgânico | **Primeiro contato** fica gravado no contato e nunca muda; cada nova conversa guarda o **último toque** |

**Na tela:** ícone do canal em posição fixa, ao lado do horário, em toda conversa da lista e no cabeçalho da conversa aberta. A origem de aquisição aparece no cartão do contato.

**Como a origem é capturada (do mais preciso ao mais simples):**
1. **Anúncio Meta "clique para WhatsApp/Direct":** a mensagem chega com a referência do anúncio (id, título, link). Captura automática.
2. **Google Ads, site e campanhas:** links rastreáveis do Chat Closer (`wa.me` com código curto na primeira mensagem, ou parâmetros UTM no site). O código é lido e removido da conversa.
3. **Sem rastro:** a IA ou o vendedor pergunta "como nos conheceu?" e marca a origem (lista fixa por empresa).

**Métricas no painel (3.7):** conversas, atendimentos, vendas e receita **por canal** e **por origem**; tempo de resposta por canal; com os gastos de anúncio importados (Meta e Google), **custo por conversa, custo por venda e retorno (ROAS)** por campanha e por anúncio.

**Ordem:** ícone e campo de canal **já (P3)**; captura do anúncio Meta e marcação manual **na P4** (junto com a IA); links rastreáveis e importação de gastos **na fase D (Marketing)**; métricas no painel na **P6** e completas na fase D.

### 3.10 Ensaio e teste em massa (antes de cada cliente entrar em produção)
- Canal **simulado** por empresa (já existe na P3): a gestão cria clientes fictícios e a equipe atende sem nada sair para o WhatsApp.
- **Teste em massa:** botão que gera N clientes (ex.: 20) de uma vez ou ao longo de alguns minutos, com mensagens variadas, em canais diferentes. Mostra ao fim: espera na fila, distribuição por vendedor, atrasos, falhas e reenvios.
- **Etapa obrigatória** antes de cada virada para produção (a primeira: EP, na P4). Depois, um segundo nível opcional com números reais de teste.

### 3.11 Avisos de mensagem nova (cartão no canto da tela) — pedido do Joel, 13/12/2026
Igual ao WhatsApp Business no computador: chega mensagem, sobe um cartão no canto inferior direito com avatar, nome, ícone do canal e o começo da mensagem. Clicar abre a conversa.

| Situação | Quem recebe |
|---|---|
| Mensagem nova de cliente numa conversa **minha** | O vendedor responsável |
| Conversa **entregue para mim** (distribuição, transferência ou fila) | O vendedor que recebeu |
| Mensagem de cliente que está **na fila** | Admin e gestor |
| Atraso de primeira resposta, fila sem vendedor | Admin e gestor |
| @menção em nota interna | Quem foi mencionado |

- **App aberto e em foco:** cartão dentro do app + som curto.
- **App aberto em outra aba, minimizado ou atrás de outra janela:** notificação do sistema (Windows, macOS, Android), contador na aba "(3) Chat Closer" e som. Precisa que a pessoa clique uma vez em **"🔔 Ativar avisos"** no topo.
- Som liga e desliga no mesmo botão. Avisos não aparecem para a conversa que já está aberta na frente da pessoa.
- **Etapa 1 (feita em 13/12/2026):** tudo acima, com o Chat Closer aberto em alguma aba.
- **Etapa 2 (junto com o app instalável, antes da virada da EP):** avisos com o app **fechado** (service worker + Web Push), no computador e no celular; foto de perfil do WhatsApp no avatar (a WAHA fornece) no lugar das iniciais.

### 3.12 Venda do Chat Closer: landing page, planos e cobrança pelo Mercado Pago da S7ven — pedido do Joel, 15/12/2026
**Quando:** depois que a EP estiver validada em produção (virada da P4 + 4 semanas das métricas do piloto, escopo v1.1 §9.4). Antes disso, só o preparo do lado do Joel (app do Mercado Pago, marca, preços).

**Objetivo:** uma empresa nova conhece o produto, escolhe o plano, paga e entra sozinha, sem a S7ven criar nada à mão.

#### Produto e módulos (decisão do Joel, 15/12/2026)
- **Um produto só (Chat Closer)** com base comum: Caixa, IA, distribuição, equipe e relatórios. Por cima, os **módulos** (motores da seção 2): Pedido e Venda, Agenda, Orçamento, Reserva.
- **Atendimento e vendas não se separam:** a IA qualifica e o vendedor fecha na mesma Caixa.
- **O cliente escolhe o segmento no fechamento** (landing com uma página por nicho). O segmento liga o módulo certo e o pacote do nicho (prompt da IA, respostas rápidas, motivos de perda, indicadores). Outros módulos entram depois como adicionais.
- **Implantação:** o assistente de primeiros passos confirma o segmento; a implantação assistida pela S7ven pode ser serviço à parte.
- **Versão para agências (proposta):** uma agência cuida de vários clientes num painel só, com relatório por cliente e retorno por anúncio (usa §3.5 e §3.9) e marca da agência.
- **Devolver a venda à Meta** (conversões de conversas do WhatsApp para otimizar campanhas) exige a API oficial; com a WAHA, a origem do anúncio é captada, mas o retorno à Meta fica para quando houver API oficial.

#### Jornada
1. **Landing page** (domínio próprio): promessa, como funciona (IA atende → vendedor fecha → gestão vê o resultado), prova (números do piloto EP, com autorização), planos, perguntas frequentes, LGPD.
2. **Escolher o plano** → cadastro curto: empresa, CNPJ, responsável, e-mail, WhatsApp, aceite do contrato e da política de privacidade (versão aceita fica gravada).
3. **Pagamento no Mercado Pago da S7ven** (checkout do próprio Mercado Pago: o Chat Closer nunca vê número de cartão).
4. **Pagamento aprovado → empresa criada automaticamente** e o responsável recebe o convite de admin (mesmo fluxo da P0). Abre o assistente de primeiros passos: conectar o WhatsApp, cadastrar horário, convidar vendedores, ensaio em massa (§3.10).

#### As três modalidades

| Modalidade | Como cobra no Mercado Pago | Fidelidade | Cancelamento |
|---|---|---|---|
| **Anual à vista** | Um pagamento único (Checkout Pro): Pix ou cartão, com opção de parcelar no cartão | 12 meses pagos de uma vez | Sem renovação automática: aviso 30, 7 e 1 dia antes de vencer, com link para renovar. Cancelar no meio do ano não devolve o valor (regra a confirmar no contrato) |
| **Anual recorrente (cobrança mensal)** | Assinatura mensal (`/preapproval`, frequência 1 mês) no cartão | 12 meses | Antes de 12 meses: multa contratual sobre as mensalidades restantes (percentual a definir). Depois de 12 meses: renova por mais 12 no mesmo formato, salvo aviso |
| **Mensal sem fidelidade** | Assinatura mensal no cartão | Nenhuma | A qualquer momento, sem multa. O acesso vai até o fim do mês já pago |

- **Preço:** a mensal é o preço cheio; a anual recorrente tem desconto; a anual à vista tem o maior desconto. Valores e percentuais: decisão do Joel (§8).
- **O que entra no pacote** (a definir com os preços): número de canais/WhatsApp, número de usuários (vendedores), volume de IA incluso por mês e o que acontece acima dele. Base já combinada na v1.1: cobrança por usuário + canal + consumo de IA.

#### Regras de cobrança
- **Inadimplência:** o Mercado Pago tenta de novo sozinho. O admin recebe aviso no app e por e-mail desde a primeira recusa. Depois da carência (sugestão: 10 dias), a empresa fica **suspensa**: entra só para ver e exportar; nada de novo é enviado (IA e vendedores param). **Mensagens de clientes continuam sendo recebidas e guardadas**, para não perder venda quando regularizar. Pagou → volta na hora.
- **Cancelamento:** nunca apaga dados na hora. A empresa pode exportar tudo por 90 dias; depois, exclusão conforme a LGPD (com registro).
- **Troca de plano:** subir de plano vale na hora (cobrança proporcional); descer vale no próximo ciclo.
- **Console S7ven:** lista de assinaturas, status (em dia, em atraso, suspensa, cancelada), receita recorrente do mês (MRR), próximos vencimentos do anual à vista, inadimplentes.
- **Nota fiscal:** emitida pela S7ven no início manualmente; automação com emissor parceiro na fase F (§7).

#### Como fica por dentro
- **App do Mercado Pago da conta S7ven** (criado pelo Joel, como foi feito para a IBLIFE): credenciais de teste e de produção e a assinatura secreta do webhook guardadas **só** como secrets do Supabase (R-70). Nada de token em nó do n8n (lição da auditoria de 14/12/2026).
- **Edge functions próprias:** `criar-checkout` (gera a preferência ou a assinatura com `external_reference` = cadastro) e `mercadopago-webhook` (confere a assinatura `x-signature`, busca o pagamento na API do Mercado Pago antes de confiar, grava uma vez só por id de evento).
- **Tabelas novas:** `planos` (com versão de preço), `assinaturas`, `cobrancas`, `pagamento_eventos` (idempotente), `empresas.situacao_cobranca`. Prazos (carência, avisos de vencimento, suspensão) no banco, com pg_cron, como o resto do produto.
- **Landing page sem webhook aberto do n8n:** o formulário fala com uma edge function com validação, limite de tentativas e proteção contra robô.
- Ensaio completo no **modo de teste** do Mercado Pago (aprovado, recusado, Pix vencido, estorno, cancelamento) antes de abrir para o público.

---

## 4. Nichos: onde o Chat Closer pode entrar

Cada nicho ganha um **pacote pronto**: prompt da IA, motivos de perda, modelo de resultado, campos do contato, mensagens de pós-venda e indicadores.

| Nicho | Motores | Exemplos de recursos do pacote |
|---|---|---|
| **Agropecuária** (EP) | Catálogo e Pedido | Recompra de ração e insumos, safra, entrega rural combinada |
| **Farmácia** (Droga Plus) | Catálogo e Pedido | Uso contínuo (lembrete de recompra), receita por foto com conferência humana, ofertas no grupo |
| **Pet shop e veterinária** | Agenda + Catálogo | Banho e tosa, vacina anual, "seu pet está pronto" |
| **Oficina, autocentro, autopeças** | Agenda + Orçamento | Revisão por km, aprovação de peça extra no WhatsApp, fotos do serviço |
| **Clínicas, odonto, estética, salão, barbearia** | Agenda | Confirmação ativa, lista de espera, sinal por Pix, retorno |
| **Energia solar, reformas, marcenaria, vidraçaria** | Orçamento | Conta de luz/medidas por foto, proposta com aceite, visita técnica agendada |
| **Imobiliária e concessionária** | Agenda + Orçamento | Visita/test drive agendado, proposta, carteira por corretor/vendedor |
| **Escolas, cursos, academias e estúdios** | Agenda + Reserva | Aula experimental, matrícula, turmas com vagas, mensalidade |
| **Eventos, igrejas, pousadas** | Reserva e Ingresso | Lugares e quartos com prazo de pagamento, check-in por QR |
| **Advocacia e contabilidade** | Orçamento + Agenda | Triagem por área, consulta agendada, honorários por proposta |

**Primeiros nichos:** agropecuária e farmácia (clientes atuais). **Próximo motor:** Agenda, com oficina e clínicas/estética como referências.

---

## 5. Fundações (antes de crescer)

1. **Estrutura de conectores:** um padrão único (`receber`, `enviar`, `sincronizar`, `status`) para canais, ERPs, gateways e emissores.
2. **Plataforma de agentes com travas no sistema, não no prompt.** Lição do piloto (loop com robô, IA travada, datas inventadas):
   - limite de respostas e corta-loop;
   - ferramentas com permissão por empresa;
   - registro de cada ação da IA;
   - custo de IA por empresa;
   - **aprovação humana** para ações sensíveis (desconto, venda, campanha).
3. **Design system** (seção 6) antes de multiplicar telas.
4. Multiempresa, permissões no banco, auditoria e LGPD (já em vigor desde a P0).
5. Cobrança da S7ven (usuário + canal + consumo de IA) e cadastro autônomo do cliente (fase 3 da v1.1).

---

## 6. Design e experiência (UI/UX)

- **Tipografia com papel definido:** uma família para títulos e números, outra para texto e interface, cada peso com função fixa (ex.: 700 títulos, 600 rótulos e botões, 500 nomes e destaques, 400 texto corrido). Números tabulares em valores e horários.
- **Escala fixa** de tamanhos, espaçamentos e raios. Estados de carregamento, vazio e erro desenhados para cada tela.
- **Celular primeiro** para o vendedor e a operação. Computador para gestão.
- **Velocidade percebida:** atalhos de teclado na caixa, respostas rápidas, nada de tela "pensando" sem aviso.
- **Três temas aprovados (dez/2026):** Claro operacional, Grafite e âmbar, Família S7ven. Cada empresa escolhe o padrão e cada usuário pode trocar o seu (R-16).

---

## 7. Ordem de entrega

| Fase | Entrega | Observação |
|---|---|---|
| **A · agora** | Piloto EP: P2 a P6 (escopo v1.1) **+ design system e redesenho de Caixa e Painel** | Em paralelo |
| **A+** | **Agente de qualidade: análise diária por closer** (conversas escritas), logo após P5/P6 | Precisa do resultado do atendimento (P5) e do painel (P6). Na EP, ganha força depois da virada (P4), quando os vendedores atendem pela caixa |
| **A++** | **Venda do Chat Closer**: landing page, planos (anual à vista, anual recorrente, mensal) e cobrança no Mercado Pago da S7ven (§3.12) | Depois da validação da EP em produção. Pré-requisitos do Joel: app do Mercado Pago, marca final, preços |
| **B** | Catálogo e Pedido + Operação (reserva, Pix, separação por código de barras) | Base: planilha de estoque da EP já lida pelo n8n; serve à Droga Plus |
| **C** | **Motor de Agenda** com SDR, sinal por Pix e várias unidades + pacotes oficina e clínica/estética | Referência de várias unidades: Ithera (~30 cidades). Para ela, a Cloud API do WhatsApp é pré-requisito |
| **C+** | **Ligações pelo Chat Closer** (VoIP com gravação) + transcrição na análise diária | Junto com a Agenda/SDR: o "ligar agora" nasce gravado |
| **D** | Marketing (Meta/Instagram, agente analista, retorno por anúncio) | Usa os dados de venda das fases anteriores |
| **E** | Orçamento e Proposta; Reserva e Ingresso | Reaproveita Agenda e Pedido |
| **F** | Fiscal e conciliação de cartões via parceiros | Quando houver demanda e volume |

**Fora da prioridade agora (decisão do Joel, 10/12/2026):** verificação da empresa e revisão do app na Meta (Cloud API, Instagram, Ads). Fica para quando houver tempo dedicado; até lá, WhatsApp pela WAHA.

---

## 8. Decisões em aberto
- Emissor fiscal, gateway e conciliador parceiros: escolher na fase correspondente, comparando custo, API e cobertura da reforma tributária.
- ERP prioritário para o conector (Bling, Tiny/Olist ou Omie), conforme a base de clientes.
- Nome e marca final do produto (antes da landing page).
- **Planos (§3.12):** preço da mensal; desconto da anual recorrente e da anual à vista (sugestão inicial: 15% e 25%); o que cada pacote inclui (canais, usuários, IA); parcelas no cartão do anual à vista; percentual da multa da anual recorrente; se há período de teste grátis; carência antes de suspender (sugestão: 10 dias).
- Política de sinal da Ithera (devolve? em que prazo? crédito para remarcar?): levantar com a empresa antes da fase C.
- Provedor de telefonia VoIP com gravação e API (custo por minuto, número local por cidade, gravação acessível por API).
- Gateway de Pix para o sinal (precisa de Pix com vencimento, aviso de pagamento e devolução por API).
