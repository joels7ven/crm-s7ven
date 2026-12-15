-- P3 · Caixa final: assinatura com o nome de quem atende, aguardando cliente, respostas rápidas e contato.
-- Roda numa transação desfeita no fim.

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local', '{"nome":"Admin A"}'),
  ('00000000-0000-0000-0000-0000000000a3', 'gestor.a@teste.local', '{"nome":"Gestor A"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'v1.a@teste.local', '{"nome":"Jozélio *Ciríaco*"}'),
  ('00000000-0000-0000-0000-0000000000a4', 'v2.a@teste.local', '{"nome":"Vendedor Dois"}'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local', '{"nome":"Admin B"}');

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
select ('40000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a', '55659900000' || n from generate_series(1, 3) n;
insert into public.contato_identidades (empresa_id, contato_id, canal_id, jid)
select '10000000-0000-0000-0000-00000000000a', ('40000000-0000-0000-0000-00000000000' || n)::uuid, '20000000-0000-0000-0000-00000000000a', '55659900000' || n || '@c.us'
from generate_series(1, 3) n;
insert into public.conversas (id, empresa_id, canal_id, contato_id)
select ('50000000-0000-0000-0000-00000000000' || n)::uuid, '10000000-0000-0000-0000-00000000000a',
       '20000000-0000-0000-0000-00000000000a', ('40000000-0000-0000-0000-00000000000' || n)::uuid from generate_series(1, 3) n;
insert into public.presencas (membro_id, empresa_id, online, modo, ultimo_sinal_em) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', now()),
  ('30000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', now());
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000001');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000002');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = '30000000-0000-0000-0000-000000000001', 'c1 com V1');

-- Assinatura ---------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_mensagem((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), 'Tenho sim!', '60000000-0000-0000-0000-000000000001');
reset role;
select teste.ok((select assinatura from public.envios where chave = '60000000-0000-0000-0000-000000000001') = '*Jozélio Ciríaco:*' || chr(10), 'assinatura com o nome do perfil, sem asteriscos do nome');
select teste.ok((public.canal_reivindicar_envio((select id from public.envios where chave = '60000000-0000-0000-0000-000000000001'), '00000000-0000-0000-0000-0000000000a2') ->> 'texto')
  = '*Jozélio Ciríaco:*' || chr(10) || 'Tenho sim!', 'a entrega leva a assinatura no topo');
-- WAHA sem id: o eco chega assinado e é vinculado; a conversa guarda o texto limpo.
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', jsonb_build_object(
  'id_externo', 'true_556599000001@c.us_ASS1', 'direcao', 'saida', 'origem', 'automacao', 'tipo', 'texto',
  'texto', '*Jozélio Ciríaco:*' || chr(10) || 'Tenho sim!', 'enviada_em', 1796782100, 'jids', jsonb_build_array('556599000001@c.us')));
select public.canal_concluir_envio((select id from public.envios where chave = '60000000-0000-0000-0000-000000000001'), true, null);
select teste.ok((select origem = 'vendedor' and texto = 'Tenho sim!' from public.mensagens where id_externo = 'true_556599000001@c.us_ASS1'), 'eco assinado vira mensagem do vendedor com texto limpo');
select teste.ok((select count(*) from public.mensagens where conversa_id = '50000000-0000-0000-0000-000000000001') = 1, 'nenhuma mensagem em dobro');
select teste.ok((select status from public.envios where chave = '60000000-0000-0000-0000-000000000001') = 'enviado', 'envio confirmado');

-- Nome que o cliente vê e assinatura desligada
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.definir_nome_exibicao('30000000-0000-0000-0000-000000000001', 'Jozélio');
select teste.recusa($$select public.definir_nome_exibicao('30000000-0000-0000-0000-000000000002', 'Outro')$$, 'vendedor não muda o nome de outro');
select teste.recusa($$select public.configurar_assinatura('10000000-0000-0000-0000-00000000000a', false, null)$$, 'vendedor não desliga a assinatura');
reset role;
select teste.ok(app.assinatura_do_membro('30000000-0000-0000-0000-000000000001') = '*Jozélio:*' || chr(10), 'nome de exibição vale na assinatura');
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select public.configurar_assinatura('10000000-0000-0000-0000-00000000000a', false, 'Atendimento A');
reset role;
select teste.ok(app.assinatura_do_membro('30000000-0000-0000-0000-000000000001') is null, 'empresa desligou a assinatura');
select teste.ok((select nome_atendimento_ia from public.empresas where id = '10000000-0000-0000-0000-00000000000a') = 'Atendimento A', 'nome da IA salvo');
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.recusa($$select public.configurar_assinatura('10000000-0000-0000-0000-00000000000a', true, null)$$, 'admin de outra empresa não configura');
reset role;

-- Aguardando cliente -------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
select teste.recusa($$select public.definir_aguardando((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), 1, true)$$, 'outro vendedor não mexe');
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.definir_aguardando((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), true);
reset role;
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = 'aguardando_cliente', 'V1 marcou aguardando cliente');
select public.encaminhar_atendimento('50000000-0000-0000-0000-000000000003');
select teste.ok((select responsavel_id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000003') = '30000000-0000-0000-0000-000000000001', 'vaga liberada: V1 (capacidade 1) recebe c3');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', jsonb_build_object(
  'id_externo', 'false_556599000001@c.us_CLI2', 'direcao', 'entrada', 'origem', 'cliente', 'tipo', 'texto',
  'texto', 'Pode mandar', 'enviada_em', 1796782200, 'jids', jsonb_build_array('556599000001@c.us')));
select teste.ok((select status from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001') = 'em_atendimento', 'cliente respondeu: volta para em atendimento');

-- Respostas rápidas --------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select public.salvar_resposta_rapida('10000000-0000-0000-0000-00000000000a', null, '/Entrega-Hoje', 'Oi {{nome}}, entregamos hoje até as 17h.');
do $$ begin
  perform public.salvar_resposta_rapida('10000000-0000-0000-0000-00000000000a', null, 'entrega-hoje', 'repetida');
  raise exception 'FALHOU: aceitou atalho repetido';
exception when unique_violation then null; end $$;
do $$ begin
  perform public.salvar_resposta_rapida('10000000-0000-0000-0000-00000000000a', null, 'com espaço', 'x');
  raise exception 'FALHOU: aceitou atalho inválido';
exception when invalid_parameter_value then null; end $$;
reset role;
select teste.ok((select atalho from public.respostas_rapidas) = 'entrega-hoje', 'atalho normalizado');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok((select count(*) from public.respostas_rapidas) = 1, 'vendedor lê as respostas da empresa');
select teste.recusa($$select public.salvar_resposta_rapida('10000000-0000-0000-0000-00000000000a', null, 'pix', 'Chave Pix')$$, 'vendedor não cadastra');
select teste.recusa($$select public.remover_resposta_rapida((select id from public.respostas_rapidas limit 1))$$, 'vendedor não remove');
select teste.recusa($$update public.respostas_rapidas set texto = 'x'$$, 'tabela não é editável pela API');
reset role;
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok((select count(*) from public.respostas_rapidas) = 0, 'empresa B não vê as respostas da A');
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000ff');
set local role authenticated;
select teste.ok((select count(*) from public.respostas_rapidas) = 0, 'usuário sem vínculo não vê');
reset role;
set local role anon;
select teste.recusa($$select * from public.respostas_rapidas$$, 'anônimo não lê');
reset role;

-- Editar contato -----------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.editar_contato('40000000-0000-0000-0000-000000000001', 'Carlos Mendes');
select teste.recusa($$select public.editar_contato('40000000-0000-0000-0000-000000000002', 'Outro')$$, 'vendedor não edita contato de outro');
reset role;
select teste.ok((select nome from public.contatos where id = '40000000-0000-0000-0000-000000000001') = 'Carlos Mendes', 'contato editado');
select teste.ok((select count(*) from public.auditoria where acao in ('contato.editar', 'membro.nome_exibicao', 'empresa.assinatura', 'resposta_rapida.salvar', 'atendimento.aguardando')) = 5, 'auditoria gravada');
