-- P1 · Espelho WAHA: gravação idempotente, contato por LID/telefone e RLS (R-03, R-10, R-11, R-14, R-72).
-- Roda numa transação desfeita no fim.

-- Preparação (superusuário) ---------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'gestor.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'vendedor.a@teste.local'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local'),
  ('00000000-0000-0000-0000-0000000000c0', 'sem.vinculo@teste.local'),
  ('00000000-0000-0000-0000-0000000000f0', 'plataforma@teste.local');

insert into public.empresas (id, nome, slug) values
  ('10000000-0000-0000-0000-00000000000a', 'Empresa A', 'empresa-a'),
  ('10000000-0000-0000-0000-00000000000b', 'Empresa B', 'empresa-b');

insert into public.membros (empresa_id, usuario_id, papel) values
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000a', 'admin'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a3', 'gestor'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'vendedor'),
  ('10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b', 'admin');

insert into public.plataforma_usuarios (usuario_id) values ('00000000-0000-0000-0000-0000000000f0');

insert into public.canais (id, empresa_id, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-00000000000a', 'Loja A', 'sessao_a', 'https://waha.teste', 'WAHA_A_HMAC', 'WAHA_A_API'),
  ('20000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-00000000000b', 'Loja B', 'sessao_b', 'https://waha.teste', 'WAHA_B_HMAC', 'WAHA_B_API'),
  ('20000000-0000-0000-0000-0000000000dd', '10000000-0000-0000-0000-00000000000a', 'Desligado', 'sessao_x', 'https://waha.teste', 'WAHA_X_HMAC', 'WAHA_X_API');
update public.canais set ativo = false where id = '20000000-0000-0000-0000-0000000000dd';

-- Gravação (como a edge function, superusuário) -------------------------------
create temporary table r (n int, j jsonb) on commit drop;

-- 1) Cliente escreve de um LID, com o telefone em SenderAlt.
insert into r values (1, public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "false_255315052380346@lid_AAA1", "direcao": "entrada", "origem": "cliente", "tipo": "texto",
  "texto": "Bom dia, tem ração?", "enviada_em": 1796782036,
  "jids": ["255315052380346@lid", "556599627715@c.us"], "telefone": "556599627715", "nome_whatsapp": "Gilberto"
}'));
select teste.ok((select (j ->> 'repetida')::boolean = false from r where n = 1), 'primeira gravação não é repetida');
select teste.ok((select count(*) from public.contatos) = 1, 'um contato criado');
select teste.ok((select telefone from public.contatos) = '556599627715', 'telefone vindo do SenderAlt');
select teste.ok((select nome_whatsapp from public.contatos) = 'Gilberto', 'nome do WhatsApp do cliente');
select teste.ok((select count(*) from public.contato_identidades) = 2, 'LID e telefone ligados ao contato');

-- 2) O mesmo evento de novo (message + message.any): não duplica (R-11).
insert into r values (2, public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "false_255315052380346@lid_AAA1", "direcao": "entrada", "origem": "cliente", "tipo": "texto",
  "texto": "Bom dia, tem ração?", "enviada_em": 1796782036,
  "jids": ["255315052380346@lid", "556599627715@c.us"], "telefone": "556599627715", "nome_whatsapp": "Gilberto"
}'));
select teste.ok((select (j ->> 'repetida')::boolean from r where n = 2), 'repetição detectada');
select teste.ok((select count(*) from public.mensagens) = 1, 'repetir o evento não duplica a mensagem');

-- 3) Resposta pelo celular da loja, só com o LID (sem RecipientAlt): mesma conversa (R-14).
insert into r values (3, public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "true_255315052380346@lid_BBB2", "direcao": "saida", "origem": "celular", "tipo": "texto",
  "texto": "Temos sim!", "enviada_em": 1796782100, "jids": ["255315052380346@lid"], "nome_whatsapp": "Ep Agropecuaria"
}'));
select teste.ok((select count(*) from public.conversas) = 1, 'resposta pelo celular cai na mesma conversa');
select teste.ok((select nome_whatsapp from public.contatos) = 'Gilberto', 'nome da loja não sobrescreve o do cliente');
select teste.ok((select origem from public.mensagens where id_externo like 'true_%') = 'celular', 'origem celular gravada');

-- 4) Bot (enviada pela API) com mídia: fica pendente.
insert into r values (4, public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "true_255315052380346@lid_CCC3", "direcao": "saida", "origem": "automacao", "tipo": "imagem",
  "enviada_em": 1796782200, "jids": ["255315052380346@lid"], "tem_midia": true, "midia_mime": "image/jpeg"
}'));
select teste.ok((select j ->> 'midia_status' from r where n = 4) = 'pendente', 'mídia nasce pendente');
select teste.ok((select total_mensagens from public.conversas) = 3, 'conversa conta 3 mensagens');
select teste.ok((select ultima_previa from public.conversas) = '[imagem]', 'prévia da última mensagem');
select teste.ok((select ultima_origem from public.conversas) = 'automacao', 'origem da última mensagem');

select public.canal_marcar_midia((select (j ->> 'mensagem_id')::uuid from r where n = 4), 'ok',
  '10000000-0000-0000-0000-00000000000a/x/y.jpg', 1234);
select teste.ok((select midia_status from public.mensagens where tipo = 'imagem') = 'ok', 'mídia marcada como ok');

-- 5) Mensagem apagada pelo cliente.
select teste.ok(public.canal_marcar_apagada('20000000-0000-0000-0000-00000000000a', 'AAA1') = 1, 'apagada pelo id curto');
select teste.ok((select apagada_em is not null from public.mensagens where id_externo like '%AAA1'), 'apagada_em preenchido');

-- 6) Mensagem antiga chegando depois não troca a prévia.
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "false_255315052380346@lid_OLD0", "direcao": "entrada", "origem": "cliente", "tipo": "texto",
  "texto": "antiga", "enviada_em": 1796700000, "jids": ["255315052380346@lid"]
}');
select teste.ok((select ultima_previa from public.conversas) = '[imagem]', 'mensagem atrasada não troca a prévia');

-- 7) Canal da empresa B e canal desativado.
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000b', '{
  "id_externo": "false_5565999990000@c.us_DDD4", "direcao": "entrada", "origem": "cliente", "tipo": "texto",
  "texto": "Oi B", "enviada_em": 1796782300, "jids": ["5565999990000@c.us"], "telefone": "5565999990000"
}');
select teste.ok((select empresa_id from public.mensagens where texto = 'Oi B') = '10000000-0000-0000-0000-00000000000b',
  'empresa deduzida do canal (R-10)');
do $$
begin
  perform public.canal_registrar_mensagem('20000000-0000-0000-0000-0000000000dd', '{
    "id_externo": "x", "direcao": "entrada", "origem": "cliente", "tipo": "texto", "jids": ["1@c.us"]}');
  raise exception 'FALHOU: canal desativado deveria recusar';
exception when invalid_parameter_value then null;
end $$;

-- Combinação inválida de direção/origem é recusada pelo banco.
do $$
begin
  perform public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
    "id_externo": "y", "direcao": "entrada", "origem": "celular", "tipo": "texto", "jids": ["255315052380346@lid"]}');
  raise exception 'FALHOU: entrada com origem celular deveria recusar';
exception when check_violation then null;
end $$;

select public.canal_registrar_evento('20000000-0000-0000-0000-00000000000a', 'message.any', 'evt_1', 'gravado');
select public.canal_registrar_evento('20000000-0000-0000-0000-00000000000a', 'message.any', 'evt_2', 'erro', 'falha de teste');
select public.canal_registrar_evento('20000000-0000-0000-0000-00000000000b', 'session.status', 'evt_3', 'gravado', null, 'WORKING');
select teste.ok((select status_sessao from public.canais where id = '20000000-0000-0000-0000-00000000000b') = 'WORKING', 'status da sessão gravado');

-- Admin A ------------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select teste.ok(teste.contar('public.mensagens') = 4, 'admin A vê as 4 mensagens da A');
select teste.ok(teste.contar('public.conversas') = 1, 'admin A vê 1 conversa');
select teste.ok(teste.contar('public.contatos') = 1, 'admin A vê 1 contato');
select teste.ok(teste.contar('public.canais') = 2, 'admin A vê os 2 canais da A');
select teste.ok(teste.contar('public.canal_eventos') = 2, 'admin A vê os eventos da A');
select teste.ok((select count(*) from public.saude_canais()) = 2, 'saúde: admin A vê só os canais da A');
select teste.ok((select erros_24h from public.saude_canais() where nome = 'Loja A') = 1, 'saúde conta o erro');
select teste.recusa($$select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{}')$$, 'usuário não grava mensagem direto');
select teste.recusa($$select public.plataforma_criar_canal_waha('10000000-0000-0000-0000-00000000000a', 'X', 's', 'https://w.teste', 'AAA_B', 'AAA_C')$$, 'admin não cadastra canal');
select teste.recusa($$update public.mensagens set texto = 'x'$$, 'mensagem não é editável pela API');
select teste.recusa($$delete from public.mensagens$$, 'mensagem não é apagável pela API');
select teste.recusa($$insert into public.contatos (empresa_id) values ('10000000-0000-0000-0000-00000000000a')$$, 'contato não é inserido direto');
reset role;

-- Gestor A ------------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select teste.ok(teste.contar('public.mensagens') = 4, 'gestor A lê a caixa espelho');
select teste.ok(teste.contar('public.canal_eventos') = 0, 'gestor não lê eventos técnicos');
select teste.recusa($$select * from public.saude_canais()$$, 'gestor não vê a saúde dos canais');
reset role;

-- Vendedor A (P1: ainda sem conversas atribuídas) --------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok(teste.contar('public.mensagens') = 0, 'vendedor não lê o espelho na P1');
select teste.ok(teste.contar('public.contatos') = 0, 'vendedor não lista contatos na P1');
select teste.ok(teste.contar('public.canais') = 0, 'vendedor não vê canais');
reset role;

-- Admin B ------------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(teste.contar('public.mensagens') = 1, 'admin B vê só a mensagem da B');
select teste.ok(not exists (select 1 from public.contatos where telefone = '556599627715'), 'admin B não vê contato da A');
select teste.ok(teste.contar('public.contato_identidades') = 1, 'admin B vê só identidades da B');
select teste.ok(teste.contar('public.canais') = 1, 'admin B vê só o canal da B');
select teste.ok((select count(*) from public.saude_canais('10000000-0000-0000-0000-00000000000a')) = 0, 'admin B não vê saúde da A');
reset role;

-- Sem vínculo --------------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000c0');
set local role authenticated;
select teste.ok(teste.contar('public.mensagens') = 0, 'sem vínculo não vê mensagens');
select teste.ok(teste.contar('public.conversas') = 0, 'sem vínculo não vê conversas');
select teste.ok(teste.contar('public.canais') = 0, 'sem vínculo não vê canais');
reset role;

-- Plataforma: vê canais e saúde, NÃO vê conteúdo (R-03) ---------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000f0');
set local role authenticated;
select teste.ok(teste.contar('public.canais') = 3, 'plataforma vê todos os canais');
select teste.ok(teste.contar('public.mensagens') = 0, 'plataforma não lê mensagens');
select teste.ok(teste.contar('public.contatos') = 0, 'plataforma não lê contatos');
select teste.ok(teste.contar('public.conversas') = 0, 'plataforma não lê conversas');
select teste.ok((select count(*) from public.saude_canais()) = 3, 'plataforma vê a saúde de todos');
select teste.ok(public.plataforma_criar_canal_waha('10000000-0000-0000-0000-00000000000b', 'Loja B2', 'sessao_b2',
  'https://waha2.teste/', 'waha_b2_hmac', 'WAHA_B2_API') is not null, 'plataforma cadastra canal');
select teste.ok((select segredo_hmac_ref from public.canais where sessao = 'sessao_b2') = 'WAHA_B2_HMAC', 'nome do secret normalizado');
select teste.ok((select url_base from public.canais where sessao = 'sessao_b2') = 'https://waha2.teste', 'barra final removida');
do $$
begin
  perform public.plataforma_criar_canal_waha('10000000-0000-0000-0000-00000000000b', 'Ruim', 's', 'http://inseguro.teste', 'AAA_B', 'AAA_C');
  raise exception 'FALHOU: URL sem https deveria recusar';
exception when invalid_parameter_value then null;
end $$;
select public.plataforma_definir_canal_ativo((select id from public.canais where sessao = 'sessao_b2'), false);
select teste.ok(not (select ativo from public.canais where sessao = 'sessao_b2'), 'plataforma desativa canal');
reset role;
select teste.ok((select count(*) from public.auditoria where acao in ('canal.criar', 'canal.desativar')) = 2, 'auditoria do canal');

-- Anônimo -------------------------------------------------------------------------
select teste.entrar(null);
set local role anon;
select teste.recusa($$select 1 from public.mensagens$$, 'anônimo não lê mensagens');
select teste.recusa($$select 1 from public.canais$$, 'anônimo não lê canais');
select teste.recusa($$select * from public.saude_canais()$$, 'anônimo não chama saude_canais');
reset role;
