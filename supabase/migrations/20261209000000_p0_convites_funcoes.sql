-- P0 · Convites e funções de escrita: criar empresa, convidar, aceitar convite, trocar papel, ativar/desativar vínculo.
-- Regras: R-02, R-03, R-04, R-06, R-07, R-72, R-74.
-- As funções públicas nascem SEM permissão de execução (R-74). O GRANT está em 20261209000100_p0_grant_funcoes.sql,
-- aplicado em produção só depois do deploy do frontend.

create table public.convites (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  email text not null check (email = lower(btrim(email)) and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  papel text not null check (papel in ('admin', 'gestor', 'vendedor', 'financeiro')),
  convidado_por uuid references auth.users (id) on delete set null,
  status text not null default 'pendente' check (status in ('pendente', 'aceito', 'cancelado')),
  criado_em timestamptz not null default now(),
  aceito_em timestamptz,
  aceito_por uuid references auth.users (id) on delete set null
);
comment on table public.convites is 'Convite de usuário para uma empresa, aceito no login pelo e-mail. R-02.';
create unique index convites_pendente_unico on public.convites (empresa_id, email) where status = 'pendente';
create index convites_email_pendente_idx on public.convites (email) where status = 'pendente';
create index convites_convidado_por_idx on public.convites (convidado_por);
create index convites_aceito_por_idx on public.convites (aceito_por);

alter table public.convites enable row level security;
revoke all on public.convites from anon;
revoke insert, update, delete, truncate, references, trigger on public.convites from authenticated;
grant select on public.convites to authenticated;

-- E-mail do usuário logado (o papel authenticated não lê auth.users).
create or replace function app.meu_email()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select lower(u.email) from auth.users u where u.id = (select auth.uid());
$$;
revoke all on function app.meu_email() from public, anon;
grant execute on function app.meu_email() to authenticated;

-- Admin da empresa e plataforma veem os convites; o convidado vê os próprios pendentes.
create policy convites_ler on public.convites
for select to authenticated
using (
  app.tem_papel(empresa_id, array['admin'])
  or app.eh_plataforma()
  or email = (select app.meu_email())
);

-- ---------------------------------------------------------------------------
-- Auxiliar interna: garante que a empresa continue com pelo menos um admin ativo.
-- ---------------------------------------------------------------------------
create or replace function app.exigir_outro_admin(p_empresa uuid, p_membro uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.membros m
    where m.empresa_id = p_empresa and m.papel = 'admin' and m.ativo and m.id <> p_membro
  ) then
    raise exception 'A empresa precisa ter pelo menos um administrador ativo.' using errcode = 'P0001';
  end if;
end;
$$;
revoke all on function app.exigir_outro_admin(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Plataforma: criar empresa (R-03)
-- ---------------------------------------------------------------------------
create or replace function public.plataforma_criar_empresa(p_nome text, p_slug text, p_fuso text default 'America/Cuiaba')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not app.eh_plataforma() then
    raise exception 'Apenas a equipe S7ven pode criar empresas.' using errcode = '42501';
  end if;
  if p_fuso is null or not exists (select 1 from pg_catalog.pg_timezone_names where name = p_fuso) then
    raise exception 'Fuso horário inválido: %', p_fuso using errcode = '22023';
  end if;

  insert into public.empresas (nome, slug, fuso, criado_por)
  values (btrim(p_nome), lower(btrim(p_slug)), p_fuso, (select auth.uid()))
  returning id into v_id;

  perform app.registrar_auditoria(v_id, 'empresa.criar', 'empresa', v_id::text, null,
    jsonb_build_object('nome', btrim(p_nome), 'slug', lower(btrim(p_slug)), 'fuso', p_fuso));
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- Convidar usuário: admin da empresa ou plataforma (R-02, R-07)
-- ---------------------------------------------------------------------------
create or replace function public.convidar_membro(p_empresa uuid, p_email text, p_papel text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text := lower(btrim(p_email));
  v_id uuid;
begin
  if not (app.tem_papel(p_empresa, array['admin']) or app.eh_plataforma()) then
    raise exception 'Sem permissão para convidar nesta empresa.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.empresas e where e.id = p_empresa and e.ativa) then
    raise exception 'Empresa inexistente ou desativada.' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.membros m join auth.users u on u.id = m.usuario_id
    where m.empresa_id = p_empresa and lower(u.email) = v_email and m.ativo
  ) then
    raise exception 'Este e-mail já é membro ativo da empresa.' using errcode = '23505';
  end if;

  -- Reenvio: um convite pendente para o mesmo e-mail é atualizado, não duplicado.
  insert into public.convites (empresa_id, email, papel, convidado_por)
  values (p_empresa, v_email, p_papel, (select auth.uid()))
  on conflict (empresa_id, email) where status = 'pendente'
  do update set papel = excluded.papel, convidado_por = excluded.convidado_por, criado_em = now()
  returning id into v_id;

  perform app.registrar_auditoria(p_empresa, 'convite.criar', 'convite', v_id::text, null,
    jsonb_build_object('email', v_email, 'papel', p_papel));
  return v_id;
end;
$$;

create or replace function public.cancelar_convite(p_convite uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
begin
  select c.empresa_id into v_empresa from public.convites c where c.id = p_convite and c.status = 'pendente';
  if v_empresa is null then
    raise exception 'Convite não encontrado ou já resolvido.' using errcode = '22023';
  end if;
  if not (app.tem_papel(v_empresa, array['admin']) or app.eh_plataforma()) then
    raise exception 'Sem permissão para cancelar este convite.' using errcode = '42501';
  end if;
  update public.convites set status = 'cancelado' where id = p_convite;
  perform app.registrar_auditoria(v_empresa, 'convite.cancelar', 'convite', p_convite::text);
end;
$$;

-- ---------------------------------------------------------------------------
-- Aceitar convites pendentes do e-mail do usuário logado (chamado pelo app após o login)
-- ---------------------------------------------------------------------------
create or replace function public.aceitar_convites()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := (select auth.uid());
  v_email text;
  v_convite record;
  v_total integer := 0;
begin
  if v_usuario is null then
    raise exception 'Faça login para aceitar convites.' using errcode = '42501';
  end if;
  select lower(u.email) into v_email from auth.users u where u.id = v_usuario;
  if v_email is null then
    return 0;
  end if;

  for v_convite in
    select c.* from public.convites c
    join public.empresas e on e.id = c.empresa_id and e.ativa
    where c.email = v_email and c.status = 'pendente'
    for update of c
  loop
    insert into public.membros (empresa_id, usuario_id, papel, ativo)
    values (v_convite.empresa_id, v_usuario, v_convite.papel, true)
    on conflict (empresa_id, usuario_id) do update set papel = excluded.papel, ativo = true;

    update public.convites set status = 'aceito', aceito_em = now(), aceito_por = v_usuario
    where id = v_convite.id;

    perform app.registrar_auditoria(v_convite.empresa_id, 'convite.aceitar', 'convite', v_convite.id::text, null,
      jsonb_build_object('usuario_id', v_usuario, 'papel', v_convite.papel));
    v_total := v_total + 1;
  end loop;
  return v_total;
end;
$$;

-- ---------------------------------------------------------------------------
-- Trocar papel e ativar/desativar vínculo: admin da empresa ou plataforma (R-06)
-- ---------------------------------------------------------------------------
create or replace function public.alterar_papel_membro(p_membro uuid, p_papel text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_atual public.membros;
begin
  select * into v_atual from public.membros m where m.id = p_membro for update;
  if v_atual.id is null then
    raise exception 'Vínculo não encontrado.' using errcode = '22023';
  end if;
  if not (app.tem_papel(v_atual.empresa_id, array['admin']) or app.eh_plataforma()) then
    raise exception 'Sem permissão para alterar papéis nesta empresa.' using errcode = '42501';
  end if;
  if p_papel not in ('admin', 'gestor', 'vendedor', 'financeiro') then
    raise exception 'Papel inválido: %', p_papel using errcode = '22023';
  end if;
  if v_atual.papel = p_papel then
    return;
  end if;
  if v_atual.papel = 'admin' and v_atual.ativo then
    perform app.exigir_outro_admin(v_atual.empresa_id, v_atual.id);
  end if;

  update public.membros set papel = p_papel where id = p_membro;
  perform app.registrar_auditoria(v_atual.empresa_id, 'membro.alterar_papel', 'membro', p_membro::text,
    jsonb_build_object('papel', v_atual.papel), jsonb_build_object('papel', p_papel));
end;
$$;

create or replace function public.definir_membro_ativo(p_membro uuid, p_ativo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_atual public.membros;
begin
  select * into v_atual from public.membros m where m.id = p_membro for update;
  if v_atual.id is null then
    raise exception 'Vínculo não encontrado.' using errcode = '22023';
  end if;
  if not (app.tem_papel(v_atual.empresa_id, array['admin']) or app.eh_plataforma()) then
    raise exception 'Sem permissão para alterar vínculos nesta empresa.' using errcode = '42501';
  end if;
  if v_atual.ativo = p_ativo then
    return;
  end if;
  if not p_ativo and v_atual.papel = 'admin' then
    perform app.exigir_outro_admin(v_atual.empresa_id, v_atual.id);
  end if;

  update public.membros set ativo = p_ativo where id = p_membro;
  perform app.registrar_auditoria(v_atual.empresa_id,
    case when p_ativo then 'membro.reativar' else 'membro.desativar' end, 'membro', p_membro::text,
    jsonb_build_object('ativo', v_atual.ativo), jsonb_build_object('ativo', p_ativo));
end;
$$;

-- R-74: nenhuma função pública nasce executável. O GRANT vem depois do deploy.
revoke all on function public.plataforma_criar_empresa(text, text, text) from public, anon, authenticated;
revoke all on function public.convidar_membro(uuid, text, text) from public, anon, authenticated;
revoke all on function public.cancelar_convite(uuid) from public, anon, authenticated;
revoke all on function public.aceitar_convites() from public, anon, authenticated;
revoke all on function public.alterar_papel_membro(uuid, text) from public, anon, authenticated;
revoke all on function public.definir_membro_ativo(uuid, boolean) from public, anon, authenticated;
