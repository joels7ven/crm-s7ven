-- P0 · Fundação: empresas, perfis, vínculos (membros), equipe da plataforma e auditoria.
-- Regras: R-01, R-02, R-03, R-04, R-06, R-07, R-72, R-73, R-74.
-- Escrita só por funções (próxima etapa da P0). Aqui as tabelas aceitam apenas leitura, conforme o RLS.

-- Funções auxiliares ficam no schema `app`, que não é exposto pela API.
create schema if not exists app;
revoke all on schema app from public;
grant usage on schema app to authenticated, service_role;

-- R-74: funções novas não nascem executáveis pelo público.
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema app revoke execute on functions from public, anon, authenticated;
-- Tabelas novas do public não nascem abertas para anônimos.
alter default privileges in schema public revoke all on tables from anon;

-- ---------------------------------------------------------------------------
-- Tabelas
-- ---------------------------------------------------------------------------

create table public.empresas (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (length(btrim(nome)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  fuso text not null default 'America/Cuiaba',
  ativa boolean not null default true,
  criado_em timestamptz not null default now(),
  criado_por uuid references auth.users (id) on delete set null
);
comment on table public.empresas is 'Cada cliente do Chat Closer (tenant). R-01.';

create table public.perfis (
  id uuid primary key references auth.users (id) on delete cascade,
  nome text,
  email text,
  criado_em timestamptz not null default now()
);
comment on table public.perfis is 'Dados públicos do usuário (nome e e-mail) para exibir na equipe.';

create table public.membros (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  usuario_id uuid not null references auth.users (id) on delete cascade,
  papel text not null check (papel in ('admin', 'gestor', 'vendedor', 'financeiro')),
  ativo boolean not null default true,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  unique (empresa_id, usuario_id)
);
comment on table public.membros is 'Vínculo usuário ↔ empresa com papel. R-02, R-06.';
create index membros_usuario_idx on public.membros (usuario_id) where ativo;

create table public.plataforma_usuarios (
  usuario_id uuid primary key references auth.users (id) on delete cascade,
  criado_em timestamptz not null default now()
);
comment on table public.plataforma_usuarios is 'Equipe S7ven (papel plataforma, global). R-03.';

create table public.auditoria (
  id bigint generated always as identity primary key,
  empresa_id uuid references public.empresas (id) on delete set null,
  ator_id uuid references auth.users (id) on delete set null,
  acao text not null,
  alvo_tipo text,
  alvo_id text,
  antes jsonb,
  depois jsonb,
  criado_em timestamptz not null default now()
);
comment on table public.auditoria is 'Trilha de auditoria; só aceita inclusão pelas funções. R-07.';
create index auditoria_empresa_idx on public.auditoria (empresa_id, criado_em desc);

-- ---------------------------------------------------------------------------
-- Funções auxiliares de acesso (usadas nas policies)
-- ---------------------------------------------------------------------------

create or replace function app.eh_plataforma()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.plataforma_usuarios p
    where p.usuario_id = (select auth.uid())
  );
$$;

create or replace function app.eh_membro(p_empresa uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.membros m
    join public.empresas e on e.id = m.empresa_id and e.ativa
    where m.empresa_id = p_empresa
      and m.usuario_id = (select auth.uid())
      and m.ativo
  );
$$;

create or replace function app.tem_papel(p_empresa uuid, p_papeis text[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.membros m
    join public.empresas e on e.id = m.empresa_id and e.ativa
    where m.empresa_id = p_empresa
      and m.usuario_id = (select auth.uid())
      and m.ativo
      and m.papel = any (p_papeis)
  );
$$;

create or replace function app.compartilha_empresa(p_outro uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.membros eu
    join public.membros outro on outro.empresa_id = eu.empresa_id and outro.ativo
    where eu.usuario_id = (select auth.uid())
      and eu.ativo
      and outro.usuario_id = p_outro
  );
$$;

grant execute on function app.eh_plataforma() to authenticated;
grant execute on function app.eh_membro(uuid) to authenticated;
grant execute on function app.tem_papel(uuid, text[]) to authenticated;
grant execute on function app.compartilha_empresa(uuid) to authenticated;

-- Auditoria: só funções internas gravam (R-07).
create or replace function app.registrar_auditoria(
  p_empresa uuid,
  p_acao text,
  p_alvo_tipo text,
  p_alvo_id text,
  p_antes jsonb default null,
  p_depois jsonb default null
)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.auditoria (empresa_id, ator_id, acao, alvo_tipo, alvo_id, antes, depois)
  values (p_empresa, (select auth.uid()), p_acao, p_alvo_tipo, p_alvo_id, p_antes, p_depois);
$$;
revoke all on function app.registrar_auditoria(uuid, text, text, text, jsonb, jsonb) from public, anon, authenticated;

-- Perfil criado junto com o usuário.
create or replace function app.criar_perfil()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.perfis (id, nome, email)
  values (new.id, nullif(new.raw_user_meta_data ->> 'nome', ''), new.email)
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function app.criar_perfil() from public, anon, authenticated;

create trigger criar_perfil_apos_cadastro
after insert on auth.users
for each row execute function app.criar_perfil();

create or replace function app.tocar_atualizado_em()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := now();
  return new;
end;
$$;
revoke all on function app.tocar_atualizado_em() from public, anon, authenticated;

create trigger membros_atualizado_em
before update on public.membros
for each row execute function app.tocar_atualizado_em();

-- ---------------------------------------------------------------------------
-- RLS e permissões (R-04, R-72)
-- ---------------------------------------------------------------------------

alter table public.empresas enable row level security;
alter table public.perfis enable row level security;
alter table public.membros enable row level security;
alter table public.plataforma_usuarios enable row level security;
alter table public.auditoria enable row level security;

revoke all on public.empresas, public.perfis, public.membros, public.plataforma_usuarios, public.auditoria from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.empresas, public.perfis, public.membros, public.plataforma_usuarios, public.auditoria
  from authenticated;
grant select on public.empresas, public.perfis, public.membros, public.plataforma_usuarios, public.auditoria
  to authenticated;

-- Empresas: membros ativos veem a própria; a plataforma vê a lista (metadados, sem conversas).
create policy empresas_ler on public.empresas
for select to authenticated
using (app.eh_membro(id) or app.eh_plataforma());

-- Perfis: o próprio, os colegas de empresa e a plataforma.
create policy perfis_ler on public.perfis
for select to authenticated
using (id = (select auth.uid()) or app.compartilha_empresa(id) or app.eh_plataforma());

-- Membros: quem é membro ativo da empresa vê a equipe; a plataforma vê todos.
create policy membros_ler on public.membros
for select to authenticated
using (app.eh_membro(empresa_id) or app.eh_plataforma());

-- Plataforma: cada um só confirma se ele mesmo é da plataforma.
create policy plataforma_ler_propria on public.plataforma_usuarios
for select to authenticated
using (usuario_id = (select auth.uid()));

-- Auditoria: admin da empresa e plataforma.
create policy auditoria_ler on public.auditoria
for select to authenticated
using (
  (empresa_id is not null and app.tem_papel(empresa_id, array['admin']))
  or app.eh_plataforma()
);
