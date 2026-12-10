# Runbook · P2 · Escalas e distribuição

## 10/12/2026 — código pronto (Claude)

### O que entrou
| Arquivo | Conteúdo |
|---|---|
| `20261210220000_p2_calendario_escalas.sql` | Calendário da empresa (expediente, feriados fixos e móveis pela Páscoa, datas especiais), `status_expediente` (única fonte de horário, R-28), escalas com almoço, folga/férias/cobertura, presença, capacidade. Funções do painel com REVOKE. |
| `20261210220100_p2_distribuicao.sql` | `atendimentos`, `atribuicoes`, `alertas`, ponteiro do rodízio; distribuição carteira → anterior → menor carga + rodízio; fila; fora do expediente com início 5 min depois da abertura; prazo de 5 min com alerta e transferência; transferir, puxar da fila, encerrar (versão conferida); vendedor passa a ler as conversas dele (contatos, conversas, mensagens e mídia). |
| `20261210220200_p2_grant_funcoes.sql` | GRANT das 16 funções do painel. **Só depois do deploy do frontend.** |
| `20261210220300_p2_relogio.sql` | pg_cron `p2-processar-prazos` a cada minuto. **Só na ativação P2+P3.** |

Telas: `/empresa/:id/escalas` (admin), Caixa com filtros, situação da loja, alertas de atraso (gestão), botão de disponibilidade e transferir/encerrar (vendedor e gestão).

### Testes
- `npm run test:db`: 4/4 arquivos. Momentos fixos em Cuiabá: quarta 10:00 aberta; sábado 12:30 fechado → segunda 07:00; 13/05 e Sexta-feira Santa (Páscoa 28/03/2027) fechados; domingo com horário especial.
- Aceite da P2 coberto: duas conversas simultâneas respeitam a capacidade; almoço, pausa, offline e sinal antigo tiram a elegibilidade; atraso gera um único alerta e transfere quando aparece outro vendedor; 13/05 fica fora do expediente; fora do expediente é distribuído às 07:05 (não às 07:02).
- RLS: vendedor A vê só as conversas dele; não vê alertas nem ponteiro; não chama `encaminhar_atendimento`/`processar_prazos`; não muda escala. Admin B não vê nada da A. Anônimo recusado.
- Prova de falha: capacidade com `<=` reprova ("c3 fica na fila"); ignorar o almoço reprova ("V1 no almoço não recebe").
- `npm test` 33 testes; lint (0 avisos), typecheck e build ok.

### Atenção na ativação
- A migration `…220100` **troca as políticas de leitura** de `contatos`, `conversas`, `mensagens` e da mídia (admin/gestor continuam iguais; vendedor ganha as conversas dele). Conferir depois: admin da EP continua vendo a caixa inteira.
- Sem atendimentos abertos, nada muda para ninguém: a IA só passa a chamar `encaminhar_atendimento` na P4.

## Roteiro de ativação (P2+P3, em teste)
1. Linha de base: contagens e md5 de empresas, membros, contatos, conversas, mensagens; políticas atuais; `cron.job`.
2. Aplicar `…220000` e `…220100`; conciliar versões; md5 do `prosrc` de cada função contra o arquivo.
3. Cadastrar o calendário da EP (seg–sex 07–18, sáb 07–12, feriados nacionais + 13/05 Cuiabá + Sexta-feira Santa) — pelo painel, depois do GRANT, ou pelo Claude com registro aqui.
4. Joel: push + Implantar. Claude: GRANT (`…220200`) e smoke como admin, gestor e vendedor.
5. Ensaio com conversas fictícias (empresa de teste), depois ligar o relógio (`…220300`).
