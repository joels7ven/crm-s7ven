# Runbook · P4 · Virada da IA da EP

## Objetivo
A IA continua fazendo o primeiro atendimento no número da loja. Quando o cliente quer comprar, em vez de mandar o link do celular do consultor, ela **encaminha pela Caixa** (`ia_encaminhar`) com o cartão-resumo, avisa o cliente e **para de responder** enquanto o vendedor atende (R-51). Uma chave por empresa, `modo_encaminhamento = link | caixa`, desfaz a virada em segundos.

## O que já está pronto no Chat Closer (13/12/2026)
| Peça | Arquivo | Para quê |
|---|---|---|
| Chave `empresas.modo_encaminhamento` (padrão `link`) e `definir_modo_encaminhamento` (admin/plataforma, auditada) | `20261213150000_p4_ferramentas_ia.sql` | Virar e desvirar |
| `ia_situacao`, `ia_encaminhar`, `ia_registrar_feedback`, `ia_historico_contato` (só chave secreta) | idem | Ferramentas da IA (R-52) |
| Edge function `ia-ferramentas` (cabeçalho `x-chave-ia` = secret `IA_FERRAMENTAS_TOKEN`) | `supabase/functions/ia-ferramentas` | Porta única do n8n para o banco; toda resposta traz `instrucao_para_ia` |
| Cartão-resumo no topo da conversa | `src/pages/CartaoResumo.tsx` | O vendedor vê o que o cliente quer sem ler tudo |

No modo `link` as ferramentas não mudam nada (a IA segue o fluxo de hoje). Testes: `supabase/tests/p4_ferramentas_ia.sql`.

## Desenho das mudanças no n8n (AGUARDA OK DO JOEL — nada foi alterado)
Fluxo **01 - EP AGRO (WAHA)**, feito numa **cópia de rascunho**, testado com o número de teste e só então publicado:

1. **Nó novo "Chat Closer: situação"** antes de "Esperar 20s (agrupar)": `POST ia-ferramentas {acao: "situacao", canal, chat_id, telefone}`.
   - `ia_pode_responder = false` → **não responde** (a mensagem já está na Caixa pelo espelho).
   - Falha de rede/tempo → segue como hoje (não trava o atendimento).
   - Guarda `modo` para o prompt.
2. **Ferramenta nova "encaminhar_equipe"** na Secretária: `POST ia-ferramentas {acao: "encaminhar", ..., resumo: {assunto, produto, quantidade, cidade, urgencia, observacao}}` com os campos preenchidos pela IA.
3. **Prompt v5.0** (mudança pequena):
   - contexto ganha a linha "Modo de encaminhamento: caixa|link";
   - seção 6 (consultor): no modo **caixa**, chamar `encaminhar_equipe` (não `consultores_vendas`), seguir a `instrucao_para_ia`, **não** mandar link e **não** chamar `agendar_confirmacao`;
   - seção 6.2 (loja fechada): no modo **caixa**, também chamar `encaminhar_equipe` — o pedido entra na fila e é distribuído às 07:05 (R-26), no lugar da planilha de pendentes do fluxo 04;
   - Financeiro continua com o link fixo (decisão D2).
4. **Sem mudança** em: corta-loop, lista Não responder, reação, áudio/imagem/PDF, avisos de chamada, `informar_direcao` (fica como está nesta etapa).
5. Fluxos **consultores_vendas** e **04 - Atendimentos Agendados**: não mudam; no modo caixa simplesmente deixam de ser chamados. Voltar para `link` os reativa.

## Pré-requisitos da virada
- [ ] Joel: criar o secret `IA_FERRAMENTAS_TOKEN` no Supabase (Edge Functions → Secrets) e a credencial **Header Auth** no n8n com nome `x-chave-ia` e o mesmo valor (valor gerado por ele, nunca no chat).
- [ ] Joel: e-mails dos 5 consultores de vendas para o convite (papel vendedor). Escalas com os almoços de hoje (estão no nó "Disponiveis" do fluxo consultores_vendas; seg–sex, sábado sem almoço).
- [ ] Calendário da EP no Chat Closer: seg–sex 07–18, sáb 07–12, feriados nacionais + **13/05 Aniversário de Tangará da Serra** + Sexta-feira Santa; distribuição 5 min após abrir.
- [ ] Treino dos consultores na empresa de ensaio + **teste em massa** (escopo v2 §3.10).
- [ ] Dia da virada com a gestão presente: `definir_modo_encaminhamento(EP, 'caixa')`; acompanhar 1 h; plano de volta: `definir_modo_encaminhamento(EP, 'link')`.

## Aceite (escopo v1.1)
IA responde antes do repasse · o cartão-resumo aparece · voltar para `link` restaura o fluxo antigo.

## Registro
- 13/12/2026 ~14:10 UTC (Claude): migration `20261213150000_p4_ferramentas_ia.sql` aplicada e conciliada; md5 das 6 funções igual ao arquivo. EP continua em `modo_encaminhamento = link` (nada muda). `ia_situacao` testada com um contato real da EP: acha a conversa; como a EP **ainda não tem calendário** no Chat Closer, `loja_aberta` sai falso — cadastrar o calendário antes da virada.
- Edge function `ia-ferramentas` v1 publicada. Responde 500 (`configuracao`) até o secret `IA_FERRAMENTAS_TOKEN` existir.
- GRANT de `definir_modo_encaminhamento` para usuários logados **não** aplicado (não há tela ainda; a virada é feita pelo Claude/plataforma).

## Ampliação pedida pelo Joel (13/12/2026) — PROPOSTA, aguarda o retorno dele

### 1. Setores: Vendas e Financeiro (depois outros)
- Cada atendimento passa a ter um **setor**. Cada pessoa da equipe atende um ou mais setores (Vendas, Financeiro).
- A IA encaminha para **Vendas** ou **Financeiro** (mesma ferramenta, campo `setor`). Vendedor e gestão também transferem entre setores ("Transferir para o Financeiro").
- A distribuição vale dentro do setor (Financeiro com uma pessoa só: recebe tudo; sem almoço, se assim configurado).
- O Financeiro vê na Caixa **só o que é do setor dele** (R-43).

### 2. Número próprio do Financeiro como segundo canal
- O número do Financeiro vira uma **segunda sessão na WAHA** (mesmo servidor), cadastrada como canal "Financeiro EP" da mesma empresa. O WhatsApp no celular do Financeiro continua funcionando junto (a WAHA entra como aparelho conectado, igual ao WhatsApp Web).
- Conversa que chega **direto no número do Financeiro** → setor Financeiro, sem IA (fornecedores, B2B, clientes que já têm o número).
- Conversa que chega **pelo número da loja** e a IA transfere → setor Financeiro, e o Financeiro responde **pelo número da loja** (o cliente não troca de número).
- **Uma Caixa só** para o Financeiro, com o ícone/nome do número em cada conversa ("Loja" ou "Financeiro") e filtro por número. A resposta sai sempre pelo número em que a conversa está.

### 3. Assinatura de quem atende
- Mensagem enviada pela Caixa sai com o nome em negrito na primeira linha:
  `*Jozélio Ciríaco*` ↵ `Bom dia! Como posso te ajudar?`
- Cada pessoa tem um **nome de exibição** (ex.: "Jozélio Ciríaco", "Financeiro EP", "Gustavo · Direção"). Liga/desliga por empresa.
- A IA assina `*Atendimento EP*` (nome configurável por empresa). Se o cliente perguntar se é robô, a IA responde com sinceridade que é o atendimento automático da loja e que uma pessoa assume quando precisar.

### 4. Gerente e Direção
- **Gerente da loja** (papel gestor): vê tudo, transfere e ganha o botão **"Assumir conversa"** — vira o responsável e responde, com a assinatura dele; o vendedor anterior fica bloqueado de enviar (R-24) e é avisado.
- **Direção** (Gustavo, Henrique): mesma capacidade. **Quando** entram fica como regra a definir com eles (ex.: só se mencionados numa nota, cliente pedir o dono, nota 1–2 na avaliação, pedido acima de X). A Caixa já terá o "Assumir"; a regra vira aviso automático depois.

### Ordem proposta
Fazer 1–4 **antes da virada**, para mudar o prompt da IA uma vez só (vendas e financeiro pela Caixa). Tarefa do Joel: conectar o número do Financeiro na WAHA (QR code) quando o canal estiver pronto.

## 15/12/2026 — calendário da EP cadastrado (Claude, com OK do Joel)
- `salvar_expediente` e `salvar_feriado` executados como admin da EP (auditoria gravada): seg–sex 07:00–18:00, sáb 07:00–12:00, domingo fechado; 10 feriados fixos (incl. 13/05 Aniversário de Tangará da Serra) + Sexta-feira Santa (Páscoa −2). Mesma tabela do fluxo `consultores_vendas`.
- Conferência (`status_expediente`): terça 15/12 16:30 aberta; 13/05/2027 feriado; Sexta-feira Santa 2027 feriado, reabre sábado 07:00.
- Consultores: dependem dos e-mails para o convite (membro exige usuário). Ao aceitar, cadastrar escala = expediente da loja e almoço seg–sex (sábado sem almoço):
  Alan Maran 11:45–13:15 · Angelo Rubens 12:30–14:00 · Nayara Figueiredo 12:30–14:00 · Jozélio Ciríaco 11:00–12:30 · Denis Garcia 11:00–12:30.

## 24/12/2026 ~10:00 (Cuiabá) — ajustes de fim de ano no n8n da EP (Claude, a pedido do Joel)
- `consultores_vendas` › Disponiveis: Nayara com `ausenteAte: "2027-01-04"` (fora da fila; volta sozinha em 05/01). Calendário com meio expediente em 24/12 e 31/12 (07:00–12:00).
- `01 - EP AGRO (WAHA)` › Normalizar WAHA: mesmo calendário + saudação para a IA com a loja fechada ("Feliz Natal" 24–25/12, "Feliz Ano Novo" 31/12–01/01), que deixa de valer sozinha depois das datas.
- O rascunho do fluxo 01 tinha alterações não publicadas do editor em "Na lista Não responder?" e "Tipo de mensagem"; voltaram aos parâmetros publicados antes de publicar (só o Normalizar mudou).
- Código testado localmente (luxon) para 24/12 a 05/01: retornos "sábado (26/12) às 07:00" e "sábado (02/01) às 07:00"; Nayara pulada até 04/01 e de volta em 05/01. Código salvo conferido byte a byte com o testado e publicado. Fluxo 04 sem mudança (abre às 07:05 nos dias de meio expediente).
- Pendente: exceções de 24/12 e 31/12 no calendário do Chat Closer (conector do Supabase sem permissão nesta sessão). Não afeta a EP enquanto o modo for "link".
