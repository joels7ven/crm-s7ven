# Regras do produto — Chat Closer (v1)

**Mantido pelo Claude.** O Codex lê e segue este arquivo, mas **nunca** o edita, restaura ou sobrescreve. Quando uma regra parecer errada ou faltar, pare e registre a dúvida no relatório da parte, com uma recomendação.

Base: `docs/produto/escopo-v1.1.md`. Quando os dois documentos divergirem, vale este arquivo.

Cada regra tem um código (R-xx) para ser citada em commits, testes e relatórios.

---

## 1. Empresas, usuários e papéis

- **R-01** Toda linha de dado de negócio pertence a **uma** empresa (`empresa_id`). Não existe dado de negócio sem empresa.
- **R-02** Papéis de empresa: `admin`, `gestor`, `vendedor`, `financeiro`. Uma pessoa pode ter vínculo com mais de uma empresa, com papel próprio em cada uma.
- **R-03** O papel `plataforma` (equipe S7ven) é global e fica fora dos vínculos de empresa. Ele **não** lê conversas, contatos nem mensagens de clientes. O acesso a esses dados só acontece por "Entrar como" (R-05).
- **R-04** As permissões valem **no banco** (RLS e funções). A tela só reflete o que o banco permite. Esconder um botão nunca é a proteção.
- **R-05** "Entrar como" exige motivo, dura no máximo 60 min, mostra uma faixa visível e grava auditoria no início e no fim.
- **R-06** Vínculo desativado perde o acesso na hora (próxima requisição), sem apagar o histórico do usuário.
- **R-07** Toda ação administrativa grava auditoria: quem, empresa, ação, alvo, antes/depois, quando. A auditoria só aceita inclusão; nunca é editada nem apagada pelo app.

## 2. Canais e mensagens

- **R-10** A empresa de uma mensagem que chega é deduzida **do canal cadastrado** (sessão/conta). Nunca vem do conteúdo da mensagem.
- **R-11** Toda mensagem recebida tem chave única `(canal_id, id_externo)`. Receber o mesmo evento de novo não duplica.
- **R-12** Segredos de canal (tokens, chaves) ficam nos secrets do Supabase ou nas credenciais do n8n. O banco guarda só uma **referência** ao segredo.
- **R-13** Mensagem interna (nota, @menção, chat interno) nunca é enviada ao cliente e fica em tabela separada das mensagens do canal.
- **R-14** Resposta enviada pelo celular no número da loja é gravada como "resposta pelo celular", sem autor, e pausa a IA na conversa.
- **R-15** Mensagem do vendedor sai pela *outbox* (`envios`) e é entregue pela edge function `enviar-mensagem` direto à WAHA do canal (decisão da P3: um salto a menos que o n8n, mesma chave do canal). Cada tentativa é reivindicada uma única vez; falha por demora só pode ser reenviada se a mensagem não apareceu no webhook.
- **R-16** Tema visual: cada empresa escolhe um tema padrão (Claro operacional, Grafite e âmbar, Família S7ven) e cada usuário pode trocar o seu.
- **R-17** Canal (por onde o cliente fala) e origem de aquisição (o que o trouxe) são dados separados. O canal de cada conversa vem do canal cadastrado. A primeira origem do contato nunca é sobrescrita; cada conversa guarda o último toque.

## 3. Disponibilidade e distribuição

- **R-20** Elegível para receber conversa nova = online **e** dentro da escala (fuso da empresa) **e** fora do intervalo **e** sem pausa manual **e** abaixo da capacidade **e** em modo **Disponível**.
- **R-21** Capacidade padrão: **3** por vendedor, configurável por empresa e por vendedor. Conversas em *Aguardando cliente* **não** contam.
- **R-22** Ordem de escolha: (1) dono do contato, se elegível e se a carteira estiver ligada; (2) vendedor anterior do mesmo assunto, se elegível; (3) menor número de conversas que ocupam vaga, com empate decidido pelo rodízio persistente; (4) ninguém elegível → fila da empresa, por prioridade e hora original de chegada.
- **R-23** O ponteiro do rodízio só avança com a loja aberta.
- **R-24** Atribuir, transferir e liberar vaga acontecem numa transação só, de forma idempotente e com **versão** da atribuição. O envio humano só é aceito se a versão for a do remetente.
- **R-25** Primeira resposta humana em até **5 min** da atribuição. Se estourar: alerta à gestão e transferência ao próximo elegível, evitando o mesmo vendedor quando houver alternativa. Resposta da IA não conta como primeira resposta.
- **R-26** Fora do expediente, a conversa fica na fila com status *fora do expediente* e é distribuída na abertura (EP: 07:05, seg–sáb, exceto feriados).
- **R-27** Modo **Externo / só meus clientes**: o vendedor recebe apenas conversas de contatos da própria carteira e as que já estavam com ele.
- **R-28** Expediente, feriados e escalas vêm de uma única função no banco (`status_expediente`). Nenhum outro lugar recalcula horário.
- **R-29** Datas e horários sempre no **fuso da empresa** (EP: `America/Cuiaba`). Nunca "Brasília" fixo.

## 4. Atendimento e conclusão

- **R-30** Inatividade é decidida pelo **autor da última mensagem**:
  - se ela for do cliente, é atraso do vendedor: aviso ao vendedor em 5 min e alerta à gestão em 10 min, **sem encerrar**;
  - se ela for do vendedor, a conversa vai para *Aguardando cliente* → lembrete interno em 24 h → encerramento com resultado pendente em 72 h.
  Os tempos são configuráveis.
- **R-31** A vaga é liberada **uma única vez** por atendimento, mesmo que o encerramento chegue repetido.
- **R-32** Resultado pendente fica visível e fora da taxa de conversão até ser preenchido.
- **R-33** Carteira: o dono do contato é o vendedor que conclui a **primeira venda** com ele. Depois disso, só admin ou gestor troca o dono.
- **R-34** Prazos e filas ficam no banco (pg_cron + tabelas com chave única). O n8n não guarda prazo nem decide destinatário.

## 5. Visibilidade

- **R-40** O vendedor vê os próprios números e a **média da equipe sem nomes**. Números nominais de outros vendedores, só gestor e admin.
- **R-41** O vendedor não exporta contatos. Exportação é permissão de admin, ou de gestor quando concedida.
- **R-42** O vendedor vê os contatos da empresa para atender, mas lista e busca em massa respeitam a permissão da empresa.
- **R-43** O financeiro vê só o que foi encaminhado a ele (fase 2).

## 6. IA

- **R-50** A IA não promete preço, estoque, prazo nem frete sem fonte de dados.
- **R-51** A IA fica pausada na conversa enquanto houver atendimento humano ativo.
- **R-52** A IA só acessa o banco pelas ferramentas publicadas (edge functions). Nunca acessa tabelas diretamente.

## 7. Integração com o n8n

- **R-60** O n8n **só envia** mensagens e orquestra a IA. Regras, destinatários, opt-out e prazos ficam no banco.
- **R-61** Contratos de webhook mudam só de forma **aditiva** e são documentados antes em `docs/webhooks.md`.

## 8. Segurança e LGPD

- **R-70** Segredos nunca em código, log, nó do n8n ou chat.
- **R-71** Dados reais só em `migration-private/` (fora do Git e do Docker).
- **R-72** Toda tabela nova nasce com RLS ligado e com teste de acesso para: membro da empresa A, membro da empresa B, usuário sem vínculo e anônimo.
- **R-73** Leitura medida no papel de cliente com `statement_timeout = 8s`. Nas policies, usar `(select auth.uid())`.
- **R-74** Funções novas nascem com `REVOKE` de `anon`/`authenticated`. O `GRANT` é feito pelo Claude depois do deploy do frontend.

## 9. Planos e cobrança (escopo v2 §3.12)

- **R-80** O Chat Closer nunca recebe nem guarda dados de cartão. Todo pagamento passa pelo checkout do Mercado Pago da S7ven.
- **R-81** Credenciais do Mercado Pago e a assinatura secreta do webhook ficam só nos secrets do Supabase.
- **R-82** Aviso do Mercado Pago só vale depois de: assinatura `x-signature` conferida **e** pagamento consultado na API do Mercado Pago. Cada evento é processado uma única vez (chave única pelo id).
- **R-83** O preço cobrado de uma empresa é o da versão do plano que ela contratou. Mudar a tabela de preços não altera quem já assinou.
- **R-84** Suspensão por falta de pagamento bloqueia envio (IA e vendedores), mas **nunca** deixa de receber e guardar mensagens de clientes, e nunca apaga dados.
- **R-85** Cancelamento libera exportação por 90 dias; a exclusão depois disso segue a LGPD e fica registrada na auditoria.
