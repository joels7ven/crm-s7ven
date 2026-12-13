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
