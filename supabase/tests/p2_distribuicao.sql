-- P2 · Calendário, escalas, presença, distribuição, fila, atraso e RLS.
-- Momentos fixos no fuso de Cuiabá (UTC-4). Quarta 09/12/2026 10:00 local = 14:00Z.
-- Roda numa transação desfeita no fim.

-- Preparação (superusuário) ---------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'gestor.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'v1.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a4', 'v2.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a5', 'v3.a@teste.local'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local');

insert into public.empresas (id, nome, slug) values
  ('10000000-0000-0000-0000-00000000000a', 'Empresa A', 'empresa-a'),
  ('10000000-0000-0000-0000-00000000000b', 'Empresa B', 'empresa-b');

insert into public.membros (id, empresa_id, usuario_id, papel) values
  ('30000000-0000-0000-0000-0000000000a0', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000a', 'admin'),
  ('30000000-0000-0000-0000-0000000000a3', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a3', 'gestor'),
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'vendedor'),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a4', 'vendedor'),
  ('30000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a5', 'vendedor'),
  ('30000000-0000-0000-0000-0000000000b0', '10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b', 'admin');

insert into public.canais (id, empresa_id, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-00000000000a', 'Loja A', 'sessao_a', 'https://waha.teste', 'WAHA_A_HMAC', 'WAHA_A_API');

insert into public.contatos (id, empresa_id, telefone)
select ('40000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a', '55659900000' || n
from generate_series(1, 7) n;
insert into public.conversas (id, empresa_id, canal_id, contato_id)
select ('50000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a',
       '20000000-0000-0000-0000-00000000000a', ('40000000-0000-0000-0000-00000000000' || n)::uuid
from generate_series(1, 7) n;

-- Calendário da EP pelo painel (admin) -------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select public.salvar_expediente('10000000-0000-0000-0000-00000000000a', '[
  {"dia":1,"abre":"07:00","fecha":"18:00"}, {"dia":2,"abre":"07:00","fecha":"18:00"},
  {"dia":3,"abre":"07:00","fecha":"18:00"}, {"dia":4,"abre":"07:00","fecha":"18:00"},
  {"dia":5,"abre":"07:00","fecha":"18:00"}, {"dia":6,"abre":"07:00","fecha":"12:00"}
]');
select public.salvar_feriado('10000000-0000-0000-0000-00000000000a', 'Aniversário de Cuiabá', 5, 13);
select public.salvar_feriado('10000000-0000-0000-0000-00000000000a', 'Natal', 12, 25);
select public.salvar_feriado('10000000-0000-0000-0000-00000000000a', 'Sexta-feira Santa', null, null, -2);
select public.salvar_excecao_calendario('10000000-0000-0000-0000-00000000000a', '2026-12-20', 'aberto_especial', '08:00', '12:00', 'Domingo de Natal');
select public.definir_capacidade_membro('30000000-0000-0000-0000-000000000001', 1);
select public.definir_capacidade_membro('30000000-0000-0000-0000-000000000002', 1);
reset role;
select teste.ok((select count(*) from public.auditoria where acao like 'calendario.%') = 5, 'auditoria do calendário');

-- status_expediente: a única fonte de horário (R-28, R-29) ------------------------
select teste.ok((select aberta from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:00Z')), 'quarta 10:00 aberta');
select teste.ok((select fecha_em = '2026-12-09 22:00Z' from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:00Z')), 'fecha às 18:00 de Cuiabá');
select teste.ok((select not aberta and motivo = 'fora_do_horario' and proxima_abertura = '2026-12-14 11:00Z'
                 from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-12 16:30Z')), 'sábado 12:30 fechado, abre segunda 07:00');
select teste.ok((select not aberta and motivo = 'feriado' and feriado = 'Aniversário de Cuiabá' and proxima_abertura = '2027-05-14 11:00Z'
                 from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2027-05-13 14:00Z')), 'feriado de 13/05 fechado');
select teste.ok((select motivo = 'feriado' and feriado = 'Sexta-feira Santa'
                 from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2027-03-26 14:00Z')), 'Sexta-feira Santa 2027 (Páscoa 28/03)');
select teste.ok((select feriado = 'Natal' from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-25 14:00Z')), 'Natal');
select teste.ok((select aberta from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-20 13:00Z')), 'domingo com horário especial aberto');
select teste.ok((select not aberta and motivo = 'sem_expediente' from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-13 14:00Z')), 'domingo comum fechado');
select teste.ok((select proxima_abertura = '2026-12-10 11:00Z' from public.status_expediente('10000000-0000-0000-0000-00000000000a', '2026-12-09 23:00Z')), 'depois das 18:00 abre amanhã 07:00');
select teste.ok(not app.loja_distribuindo('10000000-0000-0000-0000-00000000000a', '2026-12-14 11:02Z'), '07:02 ainda não distribui (R-26)');
select teste.ok(app.loja_distribuindo('10000000-0000-0000-0000-00000000000a', '2026-12-14 11:05Z'), '07:05 distribui');

-- Presença (V1 e V2 online; V3 offline) -------------------------------------------
insert into public.presencas (membro_id, empresa_id, online, modo, ultimo_sinal_em) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', '2026-12-09 14:00Z'),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', '2026-12-09 14:00Z'),
  ('30000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-00000000000a', false, 'disponivel', '2026-12-09 14:00Z');

-- Duas conversas simultâneas respeitam a capacidade (aceite da P2) -----------------
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000001', '{"assunto":"ração"}', 0, '2026-12-09 14:00Z');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000002', null, 0, '2026-12-09 14:00Z');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000003', null, 0, '2026-12-09 14:00Z');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = '30000000-0000-0000-0000-000000000001', 'c1 → V1 (rodízio)');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002') = '30000000-0000-0000-0000-000000000002', 'c2 → V2 (V1 lotado)');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003') = 'fila', 'c3 fica na fila (todos lotados)');
select teste.ok((select ultimo_membro_id from public.distribuicao_ponteiro) = '30000000-0000-0000-0000-000000000002', 'ponteiro do rodízio em V2');
select teste.ok((public.encaminhar_atendimento('50000000-0000-0000-0000-000000000001', null, 0, '2026-12-09 14:00Z') ->> 'repetido')::boolean, 'encaminhar de novo não abre outro');
select teste.ok((select count(*) from public.atendimentos) = 3, 'três atendimentos');
select teste.ok((select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = 1, 'versão 1 após atribuir');

select teste.ok((public.processar_prazos('2026-12-09 14:01Z') ->> 'distribuidos')::int = 0, 'fila parada sem vaga');
update public.membros set capacidade = 2 where id = '30000000-0000-0000-0000-000000000002';
update public.presencas set ultimo_sinal_em = '2026-12-09 14:02Z' where online;
select teste.ok((public.processar_prazos('2026-12-09 14:02Z') ->> 'distribuidos')::int = 1, 'vaga nova distribui a fila');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003') = '30000000-0000-0000-0000-000000000002', 'c3 → V2');

-- Atraso: alerta à gestão e transferência (R-25) ------------------------------------
select app.registrar_resposta_humana((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'), '2026-12-09 14:03Z');
update public.presencas set ultimo_sinal_em = '2026-12-09 14:06Z' where online;
select public.processar_prazos('2026-12-09 14:06Z');
select teste.ok((select count(*) from public.alertas) = 1, 'atraso de c1 gera alerta');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = '30000000-0000-0000-0000-000000000001', 'sem alternativa, c1 fica com V1');
select public.processar_prazos('2026-12-09 14:06:30Z');
select teste.ok((select count(*) from public.alertas) = 1, 'alerta não se repete (idempotente)');

update public.presencas set online = true where membro_id = '30000000-0000-0000-0000-000000000003';
update public.presencas set ultimo_sinal_em = '2026-12-09 14:08Z' where online;
select teste.ok((public.processar_prazos('2026-12-09 14:08Z') ->> 'transferidos')::int = 2, 'c1 e c3 transferidos');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = '30000000-0000-0000-0000-000000000003', 'c1 → V3 (alternativa apareceu)');
select teste.ok((select prioridade from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = 1, 'transferido por atraso sobe a prioridade');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003') = '30000000-0000-0000-0000-000000000001', 'c3 sai de V2 e vai para V1');
select teste.ok((select count(*) from public.alertas) = 2, 'segundo alerta (c3)');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002') = '30000000-0000-0000-0000-000000000002', 'c2 respondido não é transferido');
select teste.ok((select count(*) from public.atribuicoes where motivo = 'atraso') = 2, 'histórico registra o motivo atraso');

-- Almoço, pausa, offline e sinal antigo tiram a elegibilidade (aceite da P2) -------
update public.membros set capacidade = 3 where id = '30000000-0000-0000-0000-000000000001';
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select public.salvar_escala('30000000-0000-0000-0000-000000000001', '[
  {"dia":3,"entrada":"07:00","saida":"18:00","intervalos":[{"inicio":"11:45","fim":"13:15"}]}
]');
reset role;
update public.presencas set ultimo_sinal_em = '2026-12-09 16:00Z' where online;
select teste.ok(not exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 16:00Z') where membro_id = '30000000-0000-0000-0000-000000000001'), 'V1 no almoço (12:00) não recebe');
update public.presencas set ultimo_sinal_em = '2026-12-09 15:00Z' where online;
select teste.ok(exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 15:00Z') where membro_id = '30000000-0000-0000-0000-000000000001'), 'V1 às 11:00 recebe');
select teste.ok(not app.em_escala('30000000-0000-0000-0000-000000000001', '2026-12-10 10:00'), 'V1 sem escala na quinta');
select teste.ok(app.em_escala('30000000-0000-0000-0000-000000000003', '2026-12-10 10:00'), 'V3 sem escala segue a loja');

update public.presencas set pausa_ate = '2026-12-09 14:30Z', ultimo_sinal_em = '2026-12-09 14:20Z' where membro_id = '30000000-0000-0000-0000-000000000002';
select teste.ok(not exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:20Z') where membro_id = '30000000-0000-0000-0000-000000000002'), 'V2 em pausa não recebe');
update public.presencas set ultimo_sinal_em = '2026-12-09 14:31Z' where membro_id = '30000000-0000-0000-0000-000000000002';
select teste.ok(exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:31Z') where membro_id = '30000000-0000-0000-0000-000000000002'), 'pausa acabou, V2 volta');
update public.presencas set online = false, ultimo_sinal_em = '2026-12-09 14:31Z' where membro_id = '30000000-0000-0000-0000-000000000003';
select teste.ok(not exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:31Z') where membro_id = '30000000-0000-0000-0000-000000000003'), 'V3 offline não recebe');
update public.presencas set online = true, ultimo_sinal_em = '2026-12-09 14:20Z' where membro_id = '30000000-0000-0000-0000-000000000003';
select teste.ok(not exists (select 1 from app.candidatos('10000000-0000-0000-0000-00000000000a', '2026-12-09 14:22Z') where membro_id = '30000000-0000-0000-0000-000000000003'), 'sem sinal há 2 min não recebe');

-- Carteira e modo Externo (R-22, R-27) ---------------------------------------------
update public.presencas set pausa_ate = null, ultimo_sinal_em = '2026-12-09 14:40Z' where online;
update public.presencas set modo = 'externo' where membro_id = '30000000-0000-0000-0000-000000000002';
update public.contatos set dono_membro_id = '30000000-0000-0000-0000-000000000002' where id = '40000000-0000-0000-0000-000000000004';
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000004', null, 0, '2026-12-09 14:40Z');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000005', null, 0, '2026-12-09 14:40Z');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000004') = '30000000-0000-0000-0000-000000000002', 'cliente da carteira vai ao dono, mesmo em modo Externo');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000005') = '30000000-0000-0000-0000-000000000003', 'cliente novo não vai para quem está Externo (rodízio → V3)');
select teste.ok((select motivo from public.atribuicoes a join public.atendimentos t on t.id = a.atendimento_id
                 where t.conversa_id = '50000000-0000-0000-0000-000000000004' order by a.id desc limit 1) = 'carteira', 'motivo carteira');

-- Vendedor anterior (R-22, item 2) --------------------------------------------------
update public.atendimentos set status = 'finalizado', finalizado_em = '2026-12-09 14:41Z' where conversa_id = '50000000-0000-0000-0000-000000000001';
update public.presencas set ultimo_sinal_em = '2026-12-09 14:42Z' where online;
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000001', null, 0, '2026-12-09 14:42Z');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001' and status <> 'finalizado') = '30000000-0000-0000-0000-000000000003', 'volta para o vendedor anterior');
select teste.ok((select motivo from public.atribuicoes a join public.atendimentos t on t.id = a.atendimento_id
                 where t.conversa_id = '50000000-0000-0000-0000-000000000001' order by a.id desc limit 1) = 'anterior', 'motivo anterior');

-- Fora do expediente e distribuição na abertura (R-26) -------------------------------
update public.membros set capacidade = 10 where id = '30000000-0000-0000-0000-000000000003';
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000006', null, 0, '2026-12-12 16:30Z');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000006') = 'fora_expediente', 'sábado 12:30 fica fora do expediente');
update public.presencas set ultimo_sinal_em = '2026-12-14 11:02Z' where online;
select public.processar_prazos('2026-12-14 11:02Z');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000006') = 'fora_expediente', 'segunda 07:02 ainda espera');
update public.presencas set ultimo_sinal_em = '2026-12-14 11:06Z' where online;
select public.processar_prazos('2026-12-14 11:06Z');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000006') = 'em_atendimento', 'segunda 07:06 distribuído');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000007', null, 0, '2027-05-13 14:00Z');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000007') = 'fora_expediente', 'feriado de 13/05 tratado');
select teste.ok((select count(*) from public.atendimentos where status <> 'finalizado' and status in ('em_atendimento', 'aguardando_cliente') and responsavel_id is null) = 0, 'nenhum em atendimento sem responsável');

-- Mensagens para conferir o que o vendedor lê ------------------------------------
insert into public.mensagens (empresa_id, canal_id, conversa_id, id_externo, direcao, origem, tipo, texto, enviada_em)
values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '50000000-0000-0000-0000-000000000002', 'm2', 'entrada', 'cliente', 'texto', 'oi c2', '2026-12-09 14:00Z'),
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '50000000-0000-0000-0000-000000000003', 'm3', 'entrada', 'cliente', 'texto', 'oi c3', '2026-12-09 14:00Z');

-- RLS: vendedor V1 ------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok(exists (select 1 from public.conversas where id = '50000000-0000-0000-0000-000000000003'), 'V1 vê a conversa dele');
select teste.ok(not exists (select 1 from public.conversas where id = '50000000-0000-0000-0000-000000000002'), 'V1 não vê conversa de V2');
select teste.ok(exists (select 1 from public.mensagens where id_externo = 'm3'), 'V1 lê mensagens da conversa dele');
select teste.ok(not exists (select 1 from public.mensagens where id_externo = 'm2'), 'V1 não lê mensagens de V2');
select teste.ok(not exists (select 1 from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'), 'V1 não vê atendimento de V2');
select teste.ok(not exists (select 1 from public.contatos where id = '40000000-0000-0000-0000-000000000002'), 'V1 não vê contato de V2');
select teste.ok(teste.contar('public.presencas') = 1, 'V1 vê só a própria presença');
select teste.ok(teste.contar('public.alertas') = 0, 'V1 não vê alertas da gestão');
select teste.ok(teste.contar('public.calendario_feriados') = 3, 'V1 vê o calendário da loja');
select teste.ok(teste.contar('public.escalas') = 1, 'V1 vê a própria escala');
select teste.recusa($$select 1 from public.distribuicao_ponteiro$$, 'ninguém lê o ponteiro');
select teste.recusa($$select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000002')$$, 'vendedor não encaminha (só a IA)');
select teste.recusa($$select public.processar_prazos()$$, 'vendedor não roda o relógio');
select teste.recusa($$update public.atendimentos set responsavel_id = null$$, 'atendimento não é editável pela API');
do $$
begin
  perform public.salvar_escala('30000000-0000-0000-0000-000000000001', '[]');
  raise exception 'FALHOU: vendedor não pode mudar escala';
exception when insufficient_privilege then null;
end $$;
do $$
begin
  perform public.puxar_da_fila('10000000-0000-0000-0000-00000000000a');
  raise exception 'FALHOU: puxar da fila deveria estar desligado';
exception when insufficient_privilege then null;
end $$;
reset role;

-- RLS: gestor, empresa B, anônimo -------------------------------------------------
select set_config('teste.alertas', (select count(*) from public.alertas)::text, true);
select teste.ok(current_setting('teste.alertas')::int >= 2, 'alertas acumulados');
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select teste.ok(teste.contar('public.atendimentos') = 8, 'gestor vê todos os atendimentos');
select teste.ok(teste.contar('public.alertas') = current_setting('teste.alertas')::int, 'gestor vê os alertas');
select teste.ok(teste.contar('public.presencas') = 3, 'gestor vê a presença da equipe');
do $$
begin
  perform public.definir_presenca('10000000-0000-0000-0000-00000000000a', 'disponivel');
  raise exception 'FALHOU: gestor não tem presença de vendedor';
exception when insufficient_privilege then null;
end $$;
reset role;

select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(teste.contar('public.atendimentos') = 0, 'admin B não vê atendimentos da A');
select teste.ok(teste.contar('public.calendario_expediente') = 0, 'admin B não vê calendário da A');
select teste.ok(teste.contar('public.presencas') = 0, 'admin B não vê presença da A');
do $$
begin
  perform public.salvar_expediente('10000000-0000-0000-0000-00000000000a', '[]');
  raise exception 'FALHOU: admin B não mexe no calendário da A';
exception when insufficient_privilege then null;
end $$;
reset role;

select teste.entrar(null);
set local role anon;
select teste.recusa($$select 1 from public.atendimentos$$, 'anônimo não lê atendimentos');
select teste.recusa($$select 1 from public.calendario_expediente$$, 'anônimo não lê calendário');
select teste.recusa($$select * from public.status_expediente('10000000-0000-0000-0000-00000000000a')$$, 'anônimo não chama status_expediente');
reset role;

-- Ações do vendedor (usam o relógio real): loja aberta 24 h para o teste ---------
delete from public.calendario_excecoes where empresa_id = '10000000-0000-0000-0000-00000000000a';
delete from public.calendario_feriados where empresa_id = '10000000-0000-0000-0000-00000000000a';
delete from public.calendario_expediente where empresa_id = '10000000-0000-0000-0000-00000000000a';
insert into public.calendario_expediente (empresa_id, dia_semana, abre, fecha)
select '10000000-0000-0000-0000-00000000000a', d, '00:00', '24:00' from generate_series(1, 7) d;
update public.empresas set atraso_abertura_min = 0 where id = '10000000-0000-0000-0000-00000000000a';
delete from public.escala_intervalos;
delete from public.escalas;
update public.presencas set online = true, modo = 'disponivel', pausa_ate = null, ultimo_sinal_em = now();
update public.membros set capacidade = 5 where id = '30000000-0000-0000-0000-000000000001';
-- c3 pode ter sido transferida por atraso na segunda; volta para V1 para o teste de encerramento.
update public.atendimentos set responsavel_id = '30000000-0000-0000-0000-000000000001'
where conversa_id = '50000000-0000-0000-0000-000000000003';

select teste.entrar('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
do $$
begin
  perform public.transferir_atendimento(
    (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'),
    (select versao - 1 from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'));
  raise exception 'FALHOU: versão antiga deveria recusar';
exception when serialization_failure then null;
end $$;
select teste.ok((public.transferir_atendimento(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002')) ->> 'responsavel_id')
  in ('30000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000003'), 'V2 transfere c2 para outro elegível');
select teste.ok(exists (select 1 from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'), 'V2 ainda lê o atendimento que já foi dele');
do $$
begin
  perform public.transferir_atendimento(
    (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'),
    (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'));
  raise exception 'FALHOU: quem já não é responsável não transfere';
exception when insufficient_privilege then null;
end $$;
reset role;

select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((public.expediente_agora('10000000-0000-0000-0000-00000000000a') ->> 'aberta')::boolean, 'vendedor vê a loja aberta');
select teste.ok((public.finalizar_atendimento(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003')) ->> 'repetido')::boolean = false, 'V1 encerra c3');
select teste.ok((public.finalizar_atendimento(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003'), 0) ->> 'repetido')::boolean, 'encerrar de novo não libera vaga outra vez (R-31)');
select teste.ok((public.definir_presenca('10000000-0000-0000-0000-00000000000a', 'pausa', 10, 'almoço') ->> 'pausa_ate') is not null, 'V1 entra em pausa');
select public.sinal_presenca('10000000-0000-0000-0000-00000000000a');
reset role;
select teste.ok((select count(*) from public.atribuicoes where motivo = 'finalizado') = 1, 'encerramento registrado uma vez');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000007') = 'em_atendimento', 'vaga liberada distribui a fila na hora');
