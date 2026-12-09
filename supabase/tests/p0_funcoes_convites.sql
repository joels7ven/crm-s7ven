-- P0 · Funções de escrita e convites (R-02, R-03, R-06, R-07, R-74).
-- Roda depois de todas as migrations, inclusive o GRANT. A trava antes do GRANT é verificada pelo arquivo da migration.

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000f0', 'plataforma@teste.local'),
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local'),
  ('00000000-0000-0000-0000-0000000000c0', 'novo@teste.local');
insert into public.plataforma_usuarios (usuario_id) values ('00000000-0000-0000-0000-0000000000f0');

-- Anônimo não executa nada ------------------------------------------------------
select teste.ok(
  not has_function_privilege('anon', 'public.plataforma_criar_empresa(text, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.convidar_membro(uuid, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.aceitar_convites()', 'execute')
  and not has_function_privilege('anon', 'public.alterar_papel_membro(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'public.definir_membro_ativo(uuid, boolean)', 'execute')
  and not has_function_privilege('anon', 'public.cancelar_convite(uuid)', 'execute'),
  'anônimo não executa as funções da P0'
);

-- Plataforma cria duas empresas e convida os admins --------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000f0');
set local role authenticated;
select public.plataforma_criar_empresa('Empresa A', 'empresa-a', 'America/Cuiaba');
select public.plataforma_criar_empresa('Empresa B', 'empresa-b', 'America/Sao_Paulo');
select public.convidar_membro((select id from public.empresas where slug = 'empresa-a'), '  Admin.A@Teste.local ', 'admin');
select public.convidar_membro((select id from public.empresas where slug = 'empresa-b'), 'admin.b@teste.local', 'admin');
reset role;

do $$
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f0', true);
  set local role authenticated;
  begin
    perform public.plataforma_criar_empresa('Ruim', 'ruim', 'Brasil/Lugar');
    raise exception 'FALHOU: fuso inválido deveria ser recusado';
  exception when sqlstate '22023' then null;
  end;
  reset role;
end $$;

select teste.ok((select count(*) from public.empresas) = 2, 'plataforma criou 2 empresas');
select teste.ok((select email from public.convites where empresa_id = (select id from public.empresas where slug = 'empresa-a')) = 'admin.a@teste.local',
  'e-mail do convite é normalizado (minúsculas, sem espaços)');
select teste.ok((select count(*) from public.auditoria where acao = 'empresa.criar') = 2, 'criação de empresa vai para a auditoria');

-- Admin A aceita o convite no login ----------------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select teste.ok(teste.contar('public.convites') = 1, 'convidado vê o próprio convite pendente');
select teste.ok(public.aceitar_convites() = 1, 'admin A aceita 1 convite');
select teste.ok(public.aceitar_convites() = 0, 'aceitar de novo não duplica (idempotente)');
select teste.ok(teste.contar('public.empresas') = 1, 'admin A agora vê a empresa A');
reset role;

select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select public.aceitar_convites();
reset role;

-- Admin A convida um vendedor para a A, mas não consegue convidar para a B --------------
select teste.entrar('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select public.convidar_membro((select id from public.empresas where slug = 'empresa-a'), 'novo@teste.local', 'gestor');
select public.convidar_membro((select id from public.empresas where slug = 'empresa-a'), 'novo@teste.local', 'vendedor');
select teste.ok((select count(*) from public.convites where email = 'novo@teste.local') = 1, 'reenvio atualiza o convite pendente, sem duplicar');
select teste.ok((select papel from public.convites where email = 'novo@teste.local') = 'vendedor', 'reenvio vale o último papel');
reset role;

do $$
declare v_b uuid := (select id from public.empresas where slug = 'empresa-b');
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', true);
  set local role authenticated;
  begin
    perform public.convidar_membro(v_b, 'intruso@teste.local', 'admin');
    raise exception 'FALHOU: admin A não pode convidar para a empresa B';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.plataforma_criar_empresa('Pirata', 'pirata', 'America/Cuiaba');
    raise exception 'FALHOU: admin de empresa não cria empresa';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

-- Vendedor entra, aceita e não consegue convidar nem mudar papel --------------------
select teste.entrar('00000000-0000-0000-0000-0000000000c0');
set local role authenticated;
select teste.ok(public.aceitar_convites() = 1, 'vendedor aceita o convite');
reset role;

do $$
declare
  v_a uuid := (select id from public.empresas where slug = 'empresa-a');
  v_admin uuid := (select id from public.membros where usuario_id = '00000000-0000-0000-0000-00000000000a');
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000c0', true);
  set local role authenticated;
  begin
    perform public.convidar_membro(v_a, 'outro@teste.local', 'vendedor');
    raise exception 'FALHOU: vendedor não convida';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.alterar_papel_membro(v_admin, 'vendedor');
    raise exception 'FALHOU: vendedor não altera papel';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

-- Último admin é protegido; admin troca papel e desativa o vendedor ------------------------
do $$
declare
  v_admin uuid := (select id from public.membros where usuario_id = '00000000-0000-0000-0000-00000000000a');
  v_vend uuid := (select id from public.membros where usuario_id = '00000000-0000-0000-0000-0000000000c0');
begin
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', true);
  set local role authenticated;
  begin
    perform public.alterar_papel_membro(v_admin, 'vendedor');
    raise exception 'FALHOU: único admin não pode deixar de ser admin';
  exception when sqlstate 'P0001' then null;
  end;
  begin
    perform public.definir_membro_ativo(v_admin, false);
    raise exception 'FALHOU: único admin não pode ser desativado';
  exception when sqlstate 'P0001' then null;
  end;
  perform public.alterar_papel_membro(v_vend, 'gestor');
  perform public.definir_membro_ativo(v_vend, false);
  reset role;
end $$;

select teste.ok((select papel from public.membros where usuario_id = '00000000-0000-0000-0000-0000000000c0') = 'gestor', 'papel alterado pelo admin');
select teste.ok((select not ativo from public.membros where usuario_id = '00000000-0000-0000-0000-0000000000c0'), 'vínculo desativado pelo admin');
select teste.ok((select count(*) from public.auditoria where acao in ('membro.alterar_papel', 'membro.desativar')) = 2, 'alterações vão para a auditoria');

-- Vínculo desativado: perde o acesso na hora (R-06) -----------------------------------
select teste.entrar('00000000-0000-0000-0000-0000000000c0');
set local role authenticated;
select teste.ok(teste.contar('public.empresas') = 0, 'desativado não vê mais a empresa');
reset role;

-- Admin B não enxerga convites nem auditoria da A ------------------------------------
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(not exists (select 1 from public.convites c join public.empresas e on e.id = c.empresa_id where e.slug = 'empresa-a'), 'admin B não vê convites da A');
select teste.ok(teste.contar('public.convites') = 1, 'admin B vê só o convite da B');
reset role;

-- Situação do e-mail (só a chave secreta da edge function usa) ---------------------
select teste.ok(
  not has_function_privilege('authenticated', 'public.situacao_usuario_por_email(text)', 'execute')
  and not has_function_privilege('anon', 'public.situacao_usuario_por_email(text)', 'execute')
  and has_function_privilege('service_role', 'public.situacao_usuario_por_email(text)', 'execute'),
  'situacao_usuario_por_email é só da chave secreta'
);
insert into auth.users (email) values ('so.convidado@teste.local'); -- convite criou a conta, mas ele nunca concluiu
select teste.ok(public.situacao_usuario_por_email('ninguem@teste.local') = 'novo', 'e-mail sem conta = novo');
select teste.ok(public.situacao_usuario_por_email(' SO.CONVIDADO@teste.local ') = 'pendente', 'conta sem nenhum acesso (convite não concluído) = pendente');
select teste.ok(public.situacao_usuario_por_email('novo@teste.local') = 'pendente', 'vínculo desativado e nenhum outro acesso = pendente');
select teste.ok(public.situacao_usuario_por_email('plataforma@teste.local') = 'ativo', 'equipe S7ven = ativo');
select teste.ok(public.situacao_usuario_por_email('admin.a@teste.local') = 'ativo', 'membro ativo = ativo');
