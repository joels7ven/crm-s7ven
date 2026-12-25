-- P3 · Resposta pela caixa: envio idempotente, sem envio em dobro, bloqueio após transferência,
-- falha e reenvio, vínculo com o webhook, resposta pelo celular, pausa da IA, notas e tema.
-- Usa o relógio real: a empresa fica aberta 24 h no teste. Roda numa transação desfeita no fim.

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'gestor.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'v1.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a4', 'v2.a@teste.local'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local');

insert into public.empresas (id, nome, slug, atraso_abertura_min) values
  ('10000000-0000-0000-0000-00000000000a', 'Empresa A', 'empresa-a', 0),
  ('10000000-0000-0000-0000-00000000000b', 'Empresa B', 'empresa-b', 0);
insert into public.calendario_expediente (empresa_id, dia_semana, abre, fecha)
select '10000000-0000-0000-0000-00000000000a', d, '00:00', '24:00' from generate_series(1, 7) d;

insert into public.membros (id, empresa_id, usuario_id, papel) values
  ('30000000-0000-0000-0000-0000000000a0', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000a', 'admin'),
  ('30000000-0000-0000-0000-0000000000a3', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a3', 'gestor'),
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'vendedor'),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a4', 'vendedor'),
  ('30000000-0000-0000-0000-0000000000b0', '10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b', 'admin');
update public.membros set capacidade = 1 where papel = 'vendedor';

insert into public.canais (id, empresa_id, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-00000000000a', 'Loja A', 'sessao_a', 'https://waha.teste', 'WAHA_A_HMAC', 'WAHA_A_API');

insert into public.contatos (id, empresa_id, telefone)
select ('40000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a', '55659900000' || n
from generate_series(1, 3) n;
insert into public.contato_identidades (empresa_id, contato_id, canal_id, jid)
select '10000000-0000-0000-0000-00000000000a', ('40000000-0000-0000-0000-00000000000' || n)::uuid, '20000000-0000-0000-0000-00000000000a', j
from generate_series(1, 3) n, lateral (values ('9990' || n || '@lid'), ('55659900000' || n || '@c.us')) v(j);
insert into public.conversas (id, empresa_id, canal_id, contato_id)
select ('50000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a',
       '20000000-0000-0000-0000-00000000000a', ('40000000-0000-0000-0000-00000000000' || n)::uuid
from generate_series(1, 3) n;

insert into public.presencas (membro_id, empresa_id, online, modo, ultimo_sinal_em) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', now()),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', now());

select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000001');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000002');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = '30000000-0000-0000-0000-000000000001', 'c1 com V1');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002') = '30000000-0000-0000-0000-000000000002', 'c2 com V2');

-- Envio pelo responsável (V1) -------------------------------------------------------
select set_config('teste.at2', (select id::text from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'), true);
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Bom dia! Temos sim.', '60000000-0000-0000-0000-000000000001') ->> 'repetido')::boolean = false, 'V1 envia');
select teste.ok((public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Bom dia! Temos sim.', '60000000-0000-0000-0000-000000000001') ->> 'repetido')::boolean, 'mesmo clique de novo não duplica');
select teste.ok(teste.contar('public.envios') = 1, 'um envio só');
do $$
begin
  perform public.enviar_mensagem(
    (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    (select versao - 1 from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    'versão velha', '60000000-0000-0000-0000-0000000000f1');
  raise exception 'FALHOU: versão antiga deveria bloquear';
exception when serialization_failure then null;
end $$;
do $$
begin
  perform public.enviar_mensagem(
    current_setting('teste.at2')::uuid,
    1, 'conversa do colega', '60000000-0000-0000-0000-0000000000f2');
  raise exception 'FALHOU: V1 não envia na conversa de V2';
exception when insufficient_privilege then null;
end $$;
select teste.recusa($$select public.canal_reivindicar_envio('60000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000a2')$$, 'usuário não reivindica envio direto');
select teste.recusa($$select public.ia_pode_responder('50000000-0000-0000-0000-000000000001')$$, 'usuário não chama a ferramenta da IA');
select teste.recusa($$update public.envios set status = 'enviado'$$, 'envio não é editável pela API');
reset role;

-- Entrega (edge function, superusuário) ---------------------------------------------
create temporary table e (n int, id uuid) on commit drop;
insert into e select 1, id from public.envios where chave = '60000000-0000-0000-0000-000000000001';
select teste.ok((public.canal_reivindicar_envio((select id from e where n = 1), '00000000-0000-0000-0000-0000000000a4') ->> 'motivo') = 'outro_autor', 'só o autor dispara a entrega');
select teste.ok((public.canal_reivindicar_envio((select id from e where n = 1), '00000000-0000-0000-0000-0000000000a2') ->> 'chat_id') = '556599000001@c.us', 'entrega reivindicada, destino pelo telefone');
select teste.ok(not (public.canal_reivindicar_envio((select id from e where n = 1), '00000000-0000-0000-0000-0000000000a2') ->> 'ok')::boolean, 'segunda reivindicação recusada: nada em dobro');
select public.canal_concluir_envio((select id from e where n = 1), true, 'true_556599000001@c.us_AAA1');
select teste.ok((select status from public.envios where id = (select id from e where n = 1)) = 'enviado', 'envio confirmado');
select teste.ok((select origem = 'vendedor' and autor_membro_id = '30000000-0000-0000-0000-000000000001'
                 from public.mensagens where id_externo = 'true_556599000001@c.us_AAA1'), 'mensagem na conversa com autor V1');
select teste.ok((select resposta_atribuicao_em is not null and primeira_resposta_em is not null
                 from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), 'conta como primeira resposta humana');
select teste.ok(((public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "true_556599000001@c.us_AAA1", "direcao": "saida", "origem": "automacao", "tipo": "texto",
  "texto": "Bom dia! Temos sim.", "enviada_em": 1796782100, "jids": ["556599000001@c.us"]}')) ->> 'repetida')::boolean, 'webhook depois da confirmação não duplica');
select teste.ok((select count(*) from public.mensagens where conversa_id = '50000000-0000-0000-0000-000000000001') = 1, 'uma mensagem só');
select teste.ok((select public.canal_concluir_envio((select id from e where n = 1), true, 'outro') ->> 'repetido')::boolean, 'confirmar de novo é idempotente');

-- WAHA sem id na resposta: o webhook vincula pelo texto ----------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Segue o valor: R$ 120', '60000000-0000-0000-0000-000000000002');
reset role;
insert into e select 2, id from public.envios where chave = '60000000-0000-0000-0000-000000000002';
select public.canal_reivindicar_envio((select id from e where n = 2), '00000000-0000-0000-0000-0000000000a2');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "true_556599000001@c.us_BBB2", "direcao": "saida", "origem": "automacao", "tipo": "texto",
  "texto": "Segue o valor: R$ 120", "enviada_em": 1796782200, "jids": ["556599000001@c.us"]}');
select public.canal_concluir_envio((select id from e where n = 2), true, null);
select teste.ok((select status = 'enviado' and id_externo = 'true_556599000001@c.us_BBB2' from public.envios where id = (select id from e where n = 2)), 'vínculo pelo texto');
select teste.ok((select origem from public.mensagens where id_externo = 'true_556599000001@c.us_BBB2') = 'vendedor', 'mensagem do webhook vira do vendedor');
select teste.ok((select count(*) from public.mensagens where conversa_id = '50000000-0000-0000-0000-000000000001') = 2, 'duas mensagens, nenhuma em dobro');

-- Falha e reenvio ------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Posso separar?', '60000000-0000-0000-0000-000000000003');
reset role;
insert into e select 3, id from public.envios where chave = '60000000-0000-0000-0000-000000000003';
select public.canal_reivindicar_envio((select id from e where n = 3), '00000000-0000-0000-0000-0000000000a2');
select public.canal_concluir_envio((select id from e where n = 3), false, null, 'WAHA respondeu 503');
select teste.ok((select status = 'falhou' and erro = 'WAHA respondeu 503' from public.envios where id = (select id from e where n = 3)), 'falha aparece com o motivo');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((public.reenviar_mensagem((select id from public.envios where chave = '60000000-0000-0000-0000-000000000003')) ->> 'status') = 'pendente', 'V1 reenvia');
reset role;
select teste.ok((public.canal_reivindicar_envio((select id from e where n = 3), '00000000-0000-0000-0000-0000000000a2') ->> 'ok')::boolean, 'reenvio entra na entrega');
select public.canal_concluir_envio((select id from e where n = 3), true, 'true_556599000001@c.us_CCC3');
select teste.ok((select tentativas from public.envios where id = (select id from e where n = 3)) = 2, 'duas tentativas registradas');

-- Editar uma mensagem que falhou: sai da conversa e o texto volta para a caixa
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Olá #falha', '60000000-0000-0000-0000-000000000006');
reset role;
insert into e select 6, id from public.envios where chave = '60000000-0000-0000-0000-000000000006';
select teste.ok((public.canal_reivindicar_envio((select id from e where n = 6), '00000000-0000-0000-0000-0000000000a2') ->> 'tentativa')::int = 1, 'entrega informa a tentativa');
select public.canal_concluir_envio((select id from e where n = 6), false, null, 'Falha simulada');
select teste.entrar('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
do $$
begin
  perform public.descartar_envio((select id from public.envios where chave = '60000000-0000-0000-0000-000000000006'));
  raise exception 'FALHOU: outro vendedor não edita';
exception when insufficient_privilege then null;
end $$;
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((public.descartar_envio((select id from public.envios where chave = '60000000-0000-0000-0000-000000000006')) ->> 'texto') = 'Olá #falha', 'autor leva o texto de volta para editar');
do $$
begin
  perform public.descartar_envio((select id from public.envios where chave = '60000000-0000-0000-0000-000000000001'));
  raise exception 'FALHOU: enviada não pode ser descartada';
exception when invalid_parameter_value then null;
end $$;
reset role;
select teste.ok((select status from public.envios where id = (select id from e where n = 6)) = 'descartado', 'envio descartado');

-- Falha por demora, mas a WAHA entregou: o webhook corrige e não há reenvio em dobro
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'Chega amanhã cedo', '60000000-0000-0000-0000-000000000005');
reset role;
insert into e select 5, id from public.envios where chave = '60000000-0000-0000-0000-000000000005';
select public.canal_reivindicar_envio((select id from e where n = 5), '00000000-0000-0000-0000-0000000000a2');
select public.canal_concluir_envio((select id from e where n = 5), false, null, 'A WAHA não respondeu em 20 s.');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "true_556599000001@c.us_FFF6", "direcao": "saida", "origem": "automacao", "tipo": "texto",
  "texto": "Chega amanhã cedo", "enviada_em": 1796782300, "jids": ["556599000001@c.us"]}');
select teste.ok((select status from public.envios where id = (select id from e where n = 5)) = 'enviado', 'webhook corrige falha por demora');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((public.reenviar_mensagem((select id from public.envios where chave = '60000000-0000-0000-0000-000000000005')) ->> 'status') = 'enviado', 'reenviar não manda de novo o que já foi');
reset role;

-- Bloqueio após transferência (aceite da P3) ----------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  'rascunho que ficou pendente', '60000000-0000-0000-0000-000000000004');
reset role;
insert into e select 4, id from public.envios where chave = '60000000-0000-0000-0000-000000000004';
update public.membros set capacidade = 3 where id = '30000000-0000-0000-0000-000000000002';
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select public.transferir_atendimento(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  '30000000-0000-0000-0000-000000000002');
reset role;
select teste.ok((public.canal_reivindicar_envio((select id from e where n = 4), '00000000-0000-0000-0000-0000000000a2') ->> 'motivo') = 'bloqueado', 'pendente do vendedor anterior é bloqueado');
select teste.ok((select status from public.envios where id = (select id from e where n = 4)) = 'bloqueado', 'envio marcado como bloqueado');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
do $$
begin
  perform public.enviar_mensagem(
    (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    'depois da troca', '60000000-0000-0000-0000-0000000000f3');
  raise exception 'FALHOU: vendedor anterior deveria estar bloqueado';
exception when insufficient_privilege then null;
end $$;
select teste.ok(exists (select 1 from public.mensagens where conversa_id = '50000000-0000-0000-0000-000000000001'), 'vendedor anterior continua lendo');
reset role;

-- Resposta pelo celular e pausa da IA (R-14, R-51) ----------------------------------
select teste.ok((public.ia_pode_responder('50000000-0000-0000-0000-000000000002') ->> 'motivo') = 'atendimento_humano', 'IA pausada com atendimento humano');
select teste.ok((public.ia_pode_responder('50000000-0000-0000-0000-000000000003') ->> 'pode')::boolean, 'IA livre na conversa sem humano');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', format('{
  "id_externo": "true_99903@lid_DDD4", "direcao": "saida", "origem": "celular", "tipo": "texto",
  "texto": "Respondi pelo celular", "enviada_em": %s, "jids": ["99903@lid"]}', extract(epoch from now()))::jsonb);
select teste.ok((public.ia_pode_responder('50000000-0000-0000-0000-000000000003') ->> 'motivo') = 'resposta_pelo_celular', 'resposta pelo celular pausa a IA');
select teste.ok((public.ia_pode_responder('50000000-0000-0000-0000-000000000003', now() + interval '121 minutes') ->> 'pode')::boolean, 'pausa acaba depois de 2 h');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', format('{
  "id_externo": "true_99902@lid_EEE5", "direcao": "saida", "origem": "celular", "tipo": "texto",
  "texto": "Oi, sou eu pelo celular", "enviada_em": %s, "jids": ["99902@lid"]}', extract(epoch from now()))::jsonb);
select teste.ok((select resposta_atribuicao_em is not null from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'), 'resposta pelo celular conta como resposta humana');
select teste.ok((select origem from public.mensagens where id_externo = 'true_99902@lid_EEE5') = 'celular', 'continua marcada como celular, sem autor');

-- Notas internas e @menção (R-13) ---------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
select public.criar_nota('50000000-0000-0000-0000-000000000001', 'Gestor, posso dar 5% de desconto?',
  array['30000000-0000-0000-0000-0000000000a3', '30000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-0000000000b0']::uuid[]);
do $$
begin
  perform public.criar_nota('50000000-0000-0000-0000-000000000003', 'conversa que não é minha');
  raise exception 'FALHOU: nota em conversa alheia';
exception when insufficient_privilege then null;
end $$;
reset role;
select teste.ok((select count(*) from public.alertas where tipo = 'mencao') = 2, 'menção gera aviso só para membros da empresa');
select teste.ok((select count(*) from public.mensagens where texto like 'Gestor, posso%') = 0, 'nota nunca vira mensagem do canal');

select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok(teste.contar('public.alertas') = 1, 'V1 vê só a menção dele');
select teste.ok(teste.contar('public.notas_internas') = 1, 'V1 vê a nota da conversa que já foi dele');
reset role;

-- Tema ------------------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select public.definir_tema_empresa('10000000-0000-0000-0000-00000000000a', 'grafite');
reset role;
select teste.ok((select tema from public.empresas where id = '10000000-0000-0000-0000-00000000000a') = 'grafite', 'admin troca o tema da empresa');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
do $$
begin
  perform public.definir_tema_empresa('10000000-0000-0000-0000-00000000000a', 's7ven');
  raise exception 'FALHOU: vendedor não troca o tema da empresa';
exception when insufficient_privilege then null;
end $$;
select public.definir_meu_tema('s7ven');
do $$
begin
  perform public.definir_meu_tema('rosa');
  raise exception 'FALHOU: tema inválido';
exception when invalid_parameter_value then null;
end $$;
reset role;
select teste.ok((select tema from public.perfis where id = '00000000-0000-0000-0000-0000000000a2') = 's7ven', 'vendedor escolhe o próprio tema');

-- Canal de ensaio (simulado) --------------------------------------------------------
insert into public.canais (id, empresa_id, tipo, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-0000000000e1', '10000000-0000-0000-0000-00000000000a', 'simulado', 'Ensaio', 'ensaio', 'https://simulado.local', 'SEM_HMAC', 'SEM_API');
update public.presencas set ultimo_sinal_em = now(), pausa_ate = null;
update public.membros set capacidade = 5 where papel = 'vendedor';
-- 25/12/2026: só a equipe S7ven (plataforma) simula; o gestor da loja não.
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000f7', 's7ven@teste.local');
insert into public.plataforma_usuarios (usuario_id) values ('00000000-0000-0000-0000-0000000000f7');
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
do $$
begin
  perform public.ensaio_mensagem_cliente('20000000-0000-0000-0000-0000000000e1', '5565990000096', 'X', 'oi');
  raise exception 'FALHOU: gestor não simula cliente';
exception when insufficient_privilege then null;
end $$;
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000f7');
set local role authenticated;
select teste.ok((public.ensaio_mensagem_cliente('20000000-0000-0000-0000-0000000000e1', '+55 65 99000-0099', 'Cliente Teste', 'Quero ração de 15 kg') ->> 'status') = 'em_atendimento', 'equipe S7ven simula cliente e a conversa é distribuída');
do $$
begin
  perform public.ensaio_mensagem_cliente('20000000-0000-0000-0000-00000000000a', '5565990000099', 'X', 'oi');
  raise exception 'FALHOU: canal real não aceita simulação';
exception when invalid_parameter_value then null;
end $$;
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
do $$
begin
  perform public.ensaio_mensagem_cliente('20000000-0000-0000-0000-0000000000e1', '5565990000098', 'X', 'oi');
  raise exception 'FALHOU: vendedor não simula cliente';
exception when insufficient_privilege then null;
end $$;
reset role;
select teste.ok((select nome_whatsapp from public.contatos where telefone = '5565990000099') = 'Cliente Teste', 'contato fictício criado');
select teste.ok((select rede from public.conversas c join public.contatos ct on ct.id = c.contato_id where ct.telefone = '5565990000099') = 'whatsapp', 'conversa herda o canal (WhatsApp)');
insert into public.canais (id, empresa_id, tipo, rede, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-0000000000e2', '10000000-0000-0000-0000-00000000000a', 'simulado', 'instagram', 'Instagram de ensaio', 'ensaio-ig', 'https://simulado.local', 'SEM_HMAC', 'SEM_API');
select teste.entrar('00000000-0000-0000-0000-0000000000f7');
set local role authenticated;
select public.ensaio_mensagem_cliente('20000000-0000-0000-0000-0000000000e2', '5565990000097', 'Cliente do Direct', 'Vi no Instagram');
reset role;
select teste.ok((select c.rede from public.conversas c join public.contatos ct on ct.id = c.contato_id where ct.telefone = '5565990000097') = 'instagram', 'conversa do Instagram marcada como instagram');

-- Fila sem vendedor: aviso à gestão uma vez, e a gestão atribui na mão -------------
update public.presencas set online = false;
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000003');
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003' and status <> 'finalizado') = 'fila', 'sem ninguém disponível fica na fila');
select public.processar_prazos(now() + interval '2 minutes');
select teste.ok((select count(*) from public.alertas where tipo = 'fila_sem_vendedor') = 0, 'antes do prazo, sem aviso');
select public.processar_prazos(now() + interval '6 minutes');
select public.processar_prazos(now() + interval '7 minutes');
select teste.ok((select count(*) from public.alertas where tipo = 'fila_sem_vendedor') = 1, 'fila parada avisa a gestão uma vez');
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select teste.ok((public.transferir_atendimento(
  (select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003' and status <> 'finalizado'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003' and status <> 'finalizado'),
  '30000000-0000-0000-0000-000000000001') ->> 'status') = 'em_atendimento', 'gestor tira da fila e atribui a um vendedor');
reset role;

-- Isolamento --------------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(teste.contar('public.envios') = 0, 'admin B não vê envios da A');
select teste.ok(teste.contar('public.notas_internas') = 0, 'admin B não vê notas da A');
select teste.ok(teste.contar('public.alertas') = 0, 'admin B não vê alertas da A');
reset role;
select teste.entrar(null);
set local role anon;
select teste.recusa($$select 1 from public.envios$$, 'anônimo não lê envios');
select teste.recusa($$select 1 from public.notas_internas$$, 'anônimo não lê notas');
reset role;
