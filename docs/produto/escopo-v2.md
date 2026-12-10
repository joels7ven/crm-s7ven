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
- Direção visual escolhida pelo Joel entre 3 propostas (dez/2026) e registrada aqui depois da escolha.

---

## 7. Ordem de entrega

| Fase | Entrega | Observação |
|---|---|---|
| **A · agora** | Piloto EP: P2 a P6 (escopo v1.1) **+ design system e redesenho de Caixa e Painel** | Em paralelo |
| **B** | Catálogo e Pedido + Operação (reserva, Pix, separação por código de barras) | Base: planilha de estoque da EP já lida pelo n8n; serve à Droga Plus |
| **C** | **Motor de Agenda** + pacotes oficina e clínica/estética | Primeiro nicho de serviços |
| **D** | Marketing (Meta/Instagram, agente analista, retorno por anúncio) | Usa os dados de venda das fases anteriores |
| **E** | Orçamento e Proposta; Reserva e Ingresso | Reaproveita Agenda e Pedido |
| **F** | Fiscal e conciliação de cartões via parceiros | Quando houver demanda e volume |

**Fora da prioridade agora (decisão do Joel, 10/12/2026):** verificação da empresa e revisão do app na Meta (Cloud API, Instagram, Ads). Fica para quando houver tempo dedicado; até lá, WhatsApp pela WAHA.

---

## 8. Decisões em aberto
- Emissor fiscal, gateway e conciliador parceiros: escolher na fase correspondente, comparando custo, API e cobertura da reforma tributária.
- ERP prioritário para o conector (Bling, Tiny/Olist ou Omie), conforme a base de clientes.
- Nome e marca final do produto (antes da landing page).
