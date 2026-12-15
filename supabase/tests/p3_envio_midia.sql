-- P3 · Envio de mídia pela Caixa: foto, documento e áudio, com assinatura e vínculo do eco.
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


-- Foto sem legenda -----------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), '70000000-0000-0000-0000-000000000001',
  'imagem', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-1.jpg', 'image/jpeg', 'foto.jpg', 120000, null);
select teste.recusa($$select public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), gen_random_uuid(),
  'imagem', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000002/envio-2.jpg', 'image/jpeg', 'x.jpg', 100, null)$$, 'arquivo de outra conversa recusado');
do $$ begin
  perform public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), gen_random_uuid(),
    'imagem', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-3.jpg', 'image/jpeg', 'x.jpg', 17 * 1024 * 1024, null);
  raise exception 'FALHOU: aceitou arquivo de 17 MB';
exception when invalid_parameter_value then null; end $$;
do $$ begin
  perform public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
    (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), gen_random_uuid(),
    'imagem', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-4.exe', 'application/x-msdownload', 'x.exe', 100, null);
  raise exception 'FALHOU: aceitou formato errado';
exception when invalid_parameter_value then null; end $$;
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
select teste.recusa($$select public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000002'),
  1, gen_random_uuid(), 'imagem', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-5.jpg', 'image/jpeg', 'x.jpg', 100, null)$$, 'V2 não manda arquivo na pasta da conversa de V1');
reset role;

select set_config('teste.e1', (select id::text from public.envios where chave = '70000000-0000-0000-0000-000000000001'), true);
select teste.ok((select tipo = 'imagem' and texto = '' and assinatura is not null from public.envios where id = current_setting('teste.e1')::uuid), 'envio de foto gravado');
select teste.ok((select r ->> 'envio_tipo' = 'imagem' and r ->> 'texto' = '*Jozélio Ciríaco:*' and r ->> 'midia_mime' = 'image/jpeg'
  from (select public.canal_reivindicar_envio(current_setting('teste.e1')::uuid, '00000000-0000-0000-0000-0000000000a2') r) x), 'entrega leva o arquivo e a assinatura como legenda');
select public.canal_concluir_envio(current_setting('teste.e1')::uuid, true, 'true_556599000001@c.us_IMG1');
select teste.ok((select tipo = 'imagem' and midia_status = 'ok' and midia_path like '%/envio-1.jpg' and texto is null and origem = 'vendedor'
  from public.mensagens where id_externo = 'true_556599000001@c.us_IMG1'), 'foto aparece na conversa');
select teste.ok((select ultima_previa = '📷 Foto' from public.conversas where id = '50000000-0000-0000-0000-000000000001'), 'prévia da foto na lista');

-- Áudio: sem assinatura; eco sem id vincula pelo tipo --------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), '70000000-0000-0000-0000-000000000002',
  'audio', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-2.ogg', 'audio/ogg; codecs=opus', 'audio.ogg', 30000, null);
reset role;
select set_config('teste.e2', (select id::text from public.envios where chave = '70000000-0000-0000-0000-000000000002'), true);
select teste.ok((public.canal_reivindicar_envio(current_setting('teste.e2')::uuid, '00000000-0000-0000-0000-0000000000a2') ->> 'texto') = '', 'áudio sai sem legenda');
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', jsonb_build_object(
  'id_externo', 'true_556599000001@c.us_AUD2', 'direcao', 'saida', 'origem', 'automacao', 'tipo', 'audio',
  'enviada_em', 1796782300, 'jids', jsonb_build_array('556599000001@c.us')));
select public.canal_concluir_envio(current_setting('teste.e2')::uuid, true, null);
select teste.ok((select origem = 'vendedor' and envio_id = current_setting('teste.e2')::uuid from public.mensagens where id_externo = 'true_556599000001@c.us_AUD2'), 'eco do áudio vinculado ao envio');
select teste.ok((select status from public.envios where id = current_setting('teste.e2')::uuid) = 'enviado', 'áudio confirmado');

-- Documento com legenda
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select public.enviar_midia((select id from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'),
  (select versao from public.atendimentos where conversa_id = '50000000-0000-0000-0000-000000000001'), '70000000-0000-0000-0000-000000000003',
  'documento', '10000000-0000-0000-0000-00000000000a/50000000-0000-0000-0000-000000000001/envio-3.pdf', 'application/pdf', 'Orçamento.pdf', 50000, 'Segue o orçamento');
reset role;
select teste.ok((public.canal_reivindicar_envio((select id from public.envios where chave = '70000000-0000-0000-0000-000000000003'), '00000000-0000-0000-0000-0000000000a2') ->> 'texto')
  = '*Jozélio Ciríaco:*' || chr(10) || 'Segue o orçamento', 'documento leva assinatura e legenda');
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.recusa($$insert into public.envios (empresa_id, canal_id, conversa_id, atendimento_id, versao_atendimento, autor_membro_id, chave, texto, tipo)
  values ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '50000000-0000-0000-0000-000000000001',
          (select id from public.atendimentos limit 1), 1, '30000000-0000-0000-0000-000000000001', gen_random_uuid(), '', 'texto')$$, 'sem permissão de gravar envios direto');
reset role;
