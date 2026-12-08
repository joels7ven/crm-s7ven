-- P0 · RLS de empresas, perfis, membros, plataforma e auditoria (R-03, R-04, R-06, R-07, R-72).
-- Cada arquivo roda numa transação desfeita no fim. Cenário: empresas A e B, usuário sem vínculo, anônimo e plataforma.

-- Preparação (superusuário) ---------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local', '{"nome":"Admin A"}'),
  ('00000000-0000-0000-0000-0000000000a2', 'vendedor.a@teste.local', '{"nome":"Vendedor A"}'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local', '{"nome":"Admin B"}'),
  ('00000000-0000-0000-0000-0000000000c0', 'sem.vinculo@teste.local', '{}'),
  ('00000000-0000-0000-0000-0000000000f0', 'plataforma@teste.local', '{"nome":"S7ven"}'),
  ('00000000-0000-0000-0000-0000000000d0', 'desligado.a@teste.local', '{}');

select teste.ok((select count(*) from public.perfis) = 6, 'perfil criado automaticamente para cada usuário');

insert into public.empresas (id, nome, slug) values
  ('10000000-0000-0000-0000-00000000000a', 'Empresa A', 'empresa-a'),
  ('10000000-0000-0000-0000-00000000000b', 'Empresa B', 'empresa-b');

insert into public.membros (empresa_id, usuario_id, papel, ativo) values
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000a', 'admin', true),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'vendedor', true),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000d0', 'vendedor', false),
  ('10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b', 'admin', true);

insert into public.plataforma_usuarios (usuario_id) values ('00000000-0000-0000-0000-0000000000f0');

insert into public.auditoria (empresa_id, acao) values
  ('10000000-0000-0000-0000-00000000000a', 'teste.a'),
  ('10000000-0000-0000-0000-00000000000b', 'teste.b');

-- Admin da empresa A ------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 1, 'admin A vê só a empresa A');
select teste.ok((select nome from public.empresas) = 'Empresa A', 'admin A vê a própria empresa');
select teste.ok(teste.contar('public.membros') = 3, 'admin A vê os 3 vínculos da A');
select teste.ok(teste.contar('public.perfis') = 2, 'admin A vê o próprio perfil e os colegas ativos da A');
select teste.ok(teste.contar('public.auditoria') = 1, 'admin A vê só a auditoria da A');
select teste.ok(teste.contar('public.plataforma_usuarios') = 0, 'admin A não é da plataforma');
select teste.recusa($$insert into public.empresas (nome, slug) values ('Invasora', 'invasora')$$, 'admin não cria empresa direto na tabela');
select teste.recusa($$update public.membros set papel = 'admin'$$, 'admin não altera vínculo direto na tabela');
select teste.recusa($$delete from public.auditoria$$, 'auditoria não aceita exclusão');
select teste.recusa($$update public.auditoria set acao = 'x'$$, 'auditoria não aceita alteração');
reset role;

-- Vendedor da empresa A -------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 1, 'vendedor A vê a empresa A');
select teste.ok(teste.contar('public.auditoria') = 0, 'vendedor não lê auditoria');
select teste.recusa($$update public.perfis set nome = 'x' where id <> '00000000-0000-0000-0000-0000000000a2'$$, 'vendedor não altera perfil de colega');
reset role;

-- Vínculo desativado (R-06) ----------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000d0');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 0, 'vínculo desativado não vê a empresa');
select teste.ok(teste.contar('public.membros') = 0, 'vínculo desativado não vê a equipe');
select teste.ok(teste.contar('public.perfis') = 1, 'vínculo desativado vê só o próprio perfil');
reset role;

-- Admin da empresa B ------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 1, 'admin B vê só a empresa B');
select teste.ok(not exists (select 1 from public.empresas where slug = 'empresa-a'), 'admin B não enxerga a empresa A');
select teste.ok(not exists (select 1 from public.membros where empresa_id = '10000000-0000-0000-0000-00000000000a'), 'admin B não enxerga membros da A');
select teste.ok(not exists (select 1 from public.perfis where email like '%.a@teste.local'), 'admin B não enxerga perfis da A');
select teste.ok(teste.contar('public.auditoria') = 1, 'admin B vê só a auditoria da B');
reset role;

-- Usuário sem vínculo ---------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000c0');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 0, 'sem vínculo não vê empresas');
select teste.ok(teste.contar('public.membros') = 0, 'sem vínculo não vê membros');
select teste.ok(teste.contar('public.perfis') = 1, 'sem vínculo vê só o próprio perfil');
select teste.ok(teste.contar('public.auditoria') = 0, 'sem vínculo não vê auditoria');
reset role;

-- Anônimo ----------------------------------------------------------------------------
select teste.entrar(null);
set local role anon;
select teste.recusa($$select * from public.empresas$$, 'anônimo não lê empresas');
select teste.recusa($$select * from public.membros$$, 'anônimo não lê membros');
select teste.recusa($$select * from public.perfis$$, 'anônimo não lê perfis');
select teste.recusa($$select * from public.auditoria$$, 'anônimo não lê auditoria');
reset role;

-- Plataforma S7ven (R-03) --------------------------------------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000f0');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 2, 'plataforma vê a lista de empresas');
select teste.ok(teste.contar('public.membros') = 4, 'plataforma vê os vínculos');
select teste.ok(teste.contar('public.plataforma_usuarios') = 1, 'plataforma confirma o próprio papel');
reset role;

-- Empresa desativada: membros perdem o acesso -----------------------------------------
update public.empresas set ativa = false where slug = 'empresa-a';
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 0, 'empresa desativada some para o admin');
reset role;

-- Funções internas não são executáveis pelo cliente (R-74) ----------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select teste.recusa($$select app.registrar_auditoria(null, 'x', null, null)$$, 'cliente não grava auditoria direto');
reset role;

-- Permissões de tabela (defesa em profundidade, além do RLS) ------------------------
select teste.ok(
  not exists (
    select 1
    from unnest(array['public.empresas', 'public.perfis', 'public.membros', 'public.plataforma_usuarios', 'public.auditoria']) as t(tabela)
    cross join unnest(array['select', 'insert', 'update', 'delete']) as p(privilegio)
    where has_table_privilege('anon', t.tabela, p.privilegio)
  ),
  'anônimo não tem nenhuma permissão nas tabelas da P0'
);
select teste.ok(
  not exists (
    select 1
    from unnest(array['public.empresas', 'public.perfis', 'public.membros', 'public.plataforma_usuarios', 'public.auditoria']) as t(tabela)
    cross join unnest(array['insert', 'update', 'delete']) as p(privilegio)
    where has_table_privilege('authenticated', t.tabela, p.privilegio)
  ),
  'usuário logado não escreve direto nas tabelas da P0 (só por funções)'
);
select teste.ok(
  not has_function_privilege('authenticated', 'app.registrar_auditoria(uuid, text, text, text, jsonb, jsonb)', 'execute')
  and not has_function_privilege('anon', 'app.registrar_auditoria(uuid, text, text, text, jsonb, jsonb)', 'execute'),
  'R-74: função interna de auditoria não é executável pela API'
);
