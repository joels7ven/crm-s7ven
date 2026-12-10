-- P2 · Calendário da empresa, escalas dos vendedores e presença.
-- Regras: R-01, R-04, R-07, R-20, R-21, R-27, R-28, R-29, R-72, R-73, R-74.
-- `status_expediente` é a ÚNICA fonte de horário (R-28): IA, distribuição e prazos usam esta função.
-- Funções públicas nascem com REVOKE; o GRANT fica em 20261210220300_p2_grant_funcoes.sql (R-74).

-- ---------------------------------------------------------------------------
-- Configuração de distribuição por empresa e capacidade por vendedor (R-21)
-- ---------------------------------------------------------------------------
alter table public.empresas
  add column if not exists capacidade_padrao integer not null default 3 check (capacidade_padrao between 1 and 50),
  add column if not exists prazo_resposta_seg integer not null default 300 check (prazo_resposta_seg between 60 and 7200),
  add column if not exists carteira_ativa boolean not null default true,
  add column if not exists permitir_puxar_fila boolean not null default false;

alter table public.membros
  add column if not exists capacidade integer check (capacidade between 1 and 50);
comment on column public.membros.capacidade is 'Capacidade própria do vendedor. Nula: vale empresas.capacidade_padrao (R-21).';

-- ---------------------------------------------------------------------------
-- Calendário da empresa
-- ---------------------------------------------------------------------------
create table public.calendario_expediente (
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  dia_semana smallint not null check (dia_semana between 1 and 7), -- 1 = segunda … 7 = domingo (ISO)
  abre time not null,
  fecha time not null,
  primary key (empresa_id, dia_semana),
  check (fecha > abre)
);
comment on table public.calendario_expediente is 'Horário de funcionamento por dia da semana, no fuso da empresa (R-29). Sem linha = fechado.';

create table public.calendario_feriados (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  nome text not null check (length(btrim(nome)) between 2 and 80),
  mes smallint check (mes between 1 and 12),
  dia smallint check (dia between 1 and 31),
  pascoa_offset smallint check (pascoa_offset between -60 and 70),
  check ((mes is not null and dia is not null and pascoa_offset is null) or (mes is null and dia is null and pascoa_offset is not null))
);
comment on table public.calendario_feriados is 'Feriados que fecham a empresa: data fixa (mês/dia) ou móvel em dias a partir da Páscoa (ex.: -2 = Sexta-feira Santa).';
create index calendario_feriados_empresa_idx on public.calendario_feriados (empresa_id);

create table public.calendario_excecoes (
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  data date not null,
  tipo text not null check (tipo in ('fechado', 'aberto_especial')),
  abre time,
  fecha time,
  motivo text check (length(motivo) <= 120),
  primary key (empresa_id, data),
  check ((tipo = 'fechado' and abre is null and fecha is null) or (tipo = 'aberto_especial' and abre is not null and fecha > abre))
);
comment on table public.calendario_excecoes is 'Fechamentos pontuais ou horários especiais numa data.';

-- ---------------------------------------------------------------------------
-- Escalas dos vendedores
-- ---------------------------------------------------------------------------
create table public.escalas (
  membro_id uuid not null references public.membros (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  dia_semana smallint not null check (dia_semana between 1 and 7),
  entrada time not null,
  saida time not null,
  primary key (membro_id, dia_semana),
  check (saida > entrada)
);
comment on table public.escalas is 'Jornada do vendedor por dia da semana. Vendedor sem nenhuma linha segue o expediente da empresa.';
create index escalas_empresa_idx on public.escalas (empresa_id);

create table public.escala_intervalos (
  id uuid primary key default gen_random_uuid(),
  membro_id uuid not null references public.membros (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  dia_semana smallint not null check (dia_semana between 1 and 7),
  inicio time not null,
  fim time not null,
  check (fim > inicio)
);
comment on table public.escala_intervalos is 'Intervalos (almoço) por dia da semana. Sem linha no sábado = sem almoço no sábado (EP).';
create index escala_intervalos_membro_idx on public.escala_intervalos (membro_id, dia_semana);
create index escala_intervalos_empresa_idx on public.escala_intervalos (empresa_id);

create table public.escala_excecoes (
  id uuid primary key default gen_random_uuid(),
  membro_id uuid not null references public.membros (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  tipo text not null check (tipo in ('folga', 'ferias', 'cobertura')),
  data_inicio date not null,
  data_fim date not null,
  entrada time,
  saida time,
  motivo text check (length(motivo) <= 120),
  check (data_fim >= data_inicio),
  check ((tipo = 'cobertura' and entrada is not null and saida > entrada) or (tipo <> 'cobertura' and entrada is null and saida is null))
);
comment on table public.escala_excecoes is 'Folga, férias (sem atendimento) ou cobertura (jornada extra) em datas.';
create index escala_excecoes_membro_idx on public.escala_excecoes (membro_id, data_inicio);
create index escala_excecoes_empresa_idx on public.escala_excecoes (empresa_id);

-- ---------------------------------------------------------------------------
-- Presença (R-20, R-27)
-- ---------------------------------------------------------------------------
create table public.presencas (
  membro_id uuid primary key references public.membros (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  online boolean not null default false,
  modo text not null default 'disponivel' check (modo in ('disponivel', 'externo')),
  pausa_ate timestamptz,
  pausa_motivo text check (length(pausa_motivo) <= 80),
  ultimo_sinal_em timestamptz,
  atualizado_em timestamptz not null default now()
);
comment on table public.presencas is 'Online = online e sinal do app nos últimos 90 s. Pausa manual até pausa_ate. Modo externo: só carteira e conversas que já eram dele (R-27).';
create index presencas_empresa_idx on public.presencas (empresa_id);

-- ---------------------------------------------------------------------------
-- RLS e permissões (R-04, R-72)
-- ---------------------------------------------------------------------------
alter table public.calendario_expediente enable row level security;
alter table public.calendario_feriados enable row level security;
alter table public.calendario_excecoes enable row level security;
alter table public.escalas enable row level security;
alter table public.escala_intervalos enable row level security;
alter table public.escala_excecoes enable row level security;
alter table public.presencas enable row level security;

revoke all on public.calendario_expediente, public.calendario_feriados, public.calendario_excecoes,
  public.escalas, public.escala_intervalos, public.escala_excecoes, public.presencas from anon;
revoke insert, update, delete, truncate, references, trigger on public.calendario_expediente, public.calendario_feriados,
  public.calendario_excecoes, public.escalas, public.escala_intervalos, public.escala_excecoes, public.presencas from authenticated;
grant select on public.calendario_expediente, public.calendario_feriados, public.calendario_excecoes,
  public.escalas, public.escala_intervalos, public.escala_excecoes, public.presencas to authenticated;

-- Membros ativos da empresa do usuário (qualquer papel), resolvido uma vez por consulta (R-73).
create or replace function app.meus_membros()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.id
  from public.membros m
  join public.empresas e on e.id = m.empresa_id and e.ativa
  where m.usuario_id = (select auth.uid()) and m.ativo;
$$;
revoke all on function app.meus_membros() from public, anon;
grant execute on function app.meus_membros() to authenticated;

-- Calendário: qualquer membro da empresa lê (o vendedor vê o horário da loja); a plataforma também.
create policy calendario_expediente_ler on public.calendario_expediente for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor', 'vendedor', 'financeiro']))) or (select app.eh_plataforma()));
create policy calendario_feriados_ler on public.calendario_feriados for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor', 'vendedor', 'financeiro']))) or (select app.eh_plataforma()));
create policy calendario_excecoes_ler on public.calendario_excecoes for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor', 'vendedor', 'financeiro']))) or (select app.eh_plataforma()));

-- Escalas e presença: admin/gestor veem a equipe; cada um vê a própria.
create policy escalas_ler on public.escalas for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))) or membro_id = any (array(select app.meus_membros())));
create policy escala_intervalos_ler on public.escala_intervalos for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))) or membro_id = any (array(select app.meus_membros())));
create policy escala_excecoes_ler on public.escala_excecoes for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))) or membro_id = any (array(select app.meus_membros())));
create policy presencas_ler on public.presencas for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))) or membro_id = any (array(select app.meus_membros())));

-- ---------------------------------------------------------------------------
-- Calendário: funções (R-28, R-29)
-- ---------------------------------------------------------------------------
create or replace function app.pascoa(p_ano integer)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  a int := p_ano % 19; b int := p_ano / 100; c int := p_ano % 100; d int := b / 4; e int := b % 4;
  f int := (b + 8) / 25; g int := (b - f + 1) / 3; h int := (19 * a + b - d - g + 15) % 30;
  i int := c / 4; k int := c % 4; l int := (32 + 2 * e + 2 * i - h - k) % 7; m int := (a + 11 * h + 22 * l) / 451;
begin
  return make_date(p_ano, (h + l - 7 * m + 114) / 31, ((h + l - 7 * m + 114) % 31) + 1);
end;
$$;

create or replace function app.feriado_em(p_empresa uuid, p_data date)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select coalesce(x.motivo, 'Fechamento') from public.calendario_excecoes x
     where x.empresa_id = p_empresa and x.data = p_data and x.tipo = 'fechado'),
    (select f.nome from public.calendario_feriados f
     where f.empresa_id = p_empresa
       and ((f.mes = extract(month from p_data) and f.dia = extract(day from p_data))
            or (f.pascoa_offset is not null and app.pascoa(extract(year from p_data)::int) + f.pascoa_offset = p_data))
     order by f.nome limit 1)
  );
$$;

-- Janela de atendimento de uma data (no máximo uma): horário especial vence; feriado fecha.
create or replace function app.janela_em(p_empresa uuid, p_data date, out abre time, out fecha time)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  select x.abre, x.fecha into abre, fecha from public.calendario_excecoes x
  where x.empresa_id = p_empresa and x.data = p_data and x.tipo = 'aberto_especial';
  if abre is not null then
    return;
  end if;
  if app.feriado_em(p_empresa, p_data) is not null then
    return;
  end if;
  select c.abre, c.fecha into abre, fecha from public.calendario_expediente c
  where c.empresa_id = p_empresa and c.dia_semana = extract(isodow from p_data)::int;
end;
$$;

create or replace function public.status_expediente(
  p_empresa uuid, p_momento timestamptz default now(),
  out aberta boolean, out motivo text, out feriado text, out abre_em timestamptz, out fecha_em timestamptz,
  out proxima_abertura timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_fuso text;
  v_local timestamp;
  v_d date;
  v_ab time;
  v_fe time;
  i int;
begin
  select e.fuso into v_fuso from public.empresas e where e.id = p_empresa;
  if v_fuso is null then
    raise exception 'Empresa não encontrada.' using errcode = '22023';
  end if;
  v_local := p_momento at time zone v_fuso;
  v_d := v_local::date;
  feriado := app.feriado_em(p_empresa, v_d);
  select j.abre, j.fecha into v_ab, v_fe from app.janela_em(p_empresa, v_d) j;
  aberta := v_ab is not null and v_local::time >= v_ab and v_local::time < v_fe;

  if aberta then
    motivo := 'aberta';
    abre_em := (v_d + v_ab) at time zone v_fuso;
    fecha_em := (v_d + v_fe) at time zone v_fuso;
    feriado := null;
    return;
  end if;

  motivo := case
    when v_ab is null and feriado is not null then 'feriado'
    when v_ab is null then 'sem_expediente'
    else 'fora_do_horario' end;

  for i in 0..30 loop
    select j.abre, j.fecha into v_ab, v_fe from app.janela_em(p_empresa, v_d + i) j;
    if v_ab is not null and (v_d + i + v_ab) > v_local then
      proxima_abertura := (v_d + i + v_ab) at time zone v_fuso;
      abre_em := proxima_abertura;
      fecha_em := (v_d + i + v_fe) at time zone v_fuso;
      return;
    end if;
  end loop;
end;
$$;

-- O vendedor está na própria jornada nesse horário local? (não confere a loja nem a presença)
create or replace function app.em_escala(p_membro uuid, p_local timestamp)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_d date := p_local::date;
  v_t time := p_local::time;
  v_dow int := extract(isodow from p_local)::int;
begin
  if exists (select 1 from public.escala_excecoes x
             where x.membro_id = p_membro and v_d between x.data_inicio and x.data_fim and x.tipo in ('folga', 'ferias')) then
    return false;
  end if;
  if exists (select 1 from public.escala_excecoes x
             where x.membro_id = p_membro and v_d between x.data_inicio and x.data_fim and x.tipo = 'cobertura'
               and v_t >= x.entrada and v_t < x.saida) then
    return true;
  end if;
  if exists (select 1 from public.escalas s where s.membro_id = p_membro)
     and not exists (select 1 from public.escalas s
                     where s.membro_id = p_membro and s.dia_semana = v_dow and v_t >= s.entrada and v_t < s.saida) then
    return false;
  end if;
  return not exists (select 1 from public.escala_intervalos i
                     where i.membro_id = p_membro and i.dia_semana = v_dow and v_t >= i.inicio and v_t < i.fim);
end;
$$;

revoke all on function app.pascoa(integer) from public, anon, authenticated;
revoke all on function app.feriado_em(uuid, date) from public, anon, authenticated;
revoke all on function app.janela_em(uuid, date) from public, anon, authenticated;
revoke all on function app.em_escala(uuid, timestamp) from public, anon, authenticated;
revoke all on function public.status_expediente(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.status_expediente(uuid, timestamptz) to service_role;

-- ---------------------------------------------------------------------------
-- Escrita do calendário, escalas, presença e configuração (REVOKE até o deploy, R-74)
-- ---------------------------------------------------------------------------
create or replace function app.exigir_admin(p_empresa uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (app.tem_papel(p_empresa, array['admin']) or app.eh_plataforma()) then
    raise exception 'Apenas o administrador da empresa pode alterar isso.' using errcode = '42501';
  end if;
end;
$$;
revoke all on function app.exigir_admin(uuid) from public, anon, authenticated;

-- Expediente da semana inteira de uma vez: [{"dia":1,"abre":"07:00","fecha":"18:00"}, ...]. Dia ausente = fechado.
create or replace function public.salvar_expediente(p_empresa uuid, p_dias jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_antes jsonb;
begin
  perform app.exigir_admin(p_empresa);
  if jsonb_typeof(p_dias) is distinct from 'array' then
    raise exception 'Informe a lista de dias.' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(to_jsonb(c) - 'empresa_id' order by c.dia_semana), '[]') into v_antes
  from public.calendario_expediente c where c.empresa_id = p_empresa;
  delete from public.calendario_expediente where empresa_id = p_empresa;
  insert into public.calendario_expediente (empresa_id, dia_semana, abre, fecha)
  select p_empresa, (d ->> 'dia')::smallint, (d ->> 'abre')::time, (d ->> 'fecha')::time
  from jsonb_array_elements(p_dias) d;
  perform app.registrar_auditoria(p_empresa, 'calendario.expediente', 'empresa', p_empresa::text, v_antes, p_dias);
end;
$$;

create or replace function public.salvar_feriado(p_empresa uuid, p_nome text, p_mes int default null, p_dia int default null, p_pascoa_offset int default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  perform app.exigir_admin(p_empresa);
  insert into public.calendario_feriados (empresa_id, nome, mes, dia, pascoa_offset)
  values (p_empresa, btrim(p_nome), p_mes, p_dia, p_pascoa_offset)
  returning id into v_id;
  perform app.registrar_auditoria(p_empresa, 'calendario.feriado.criar', 'feriado', v_id::text, null,
    jsonb_build_object('nome', p_nome, 'mes', p_mes, 'dia', p_dia, 'pascoa_offset', p_pascoa_offset));
  return v_id;
end;
$$;

create or replace function public.remover_feriado(p_feriado uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.calendario_feriados;
begin
  select * into v from public.calendario_feriados where id = p_feriado;
  if v.id is null then
    raise exception 'Feriado não encontrado.' using errcode = '22023';
  end if;
  perform app.exigir_admin(v.empresa_id);
  delete from public.calendario_feriados where id = p_feriado;
  perform app.registrar_auditoria(v.empresa_id, 'calendario.feriado.remover', 'feriado', p_feriado::text, to_jsonb(v), null);
end;
$$;

-- Exceção numa data: p_tipo 'fechado' | 'aberto_especial' | null (remove).
create or replace function public.salvar_excecao_calendario(p_empresa uuid, p_data date, p_tipo text, p_abre time default null, p_fecha time default null, p_motivo text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app.exigir_admin(p_empresa);
  delete from public.calendario_excecoes where empresa_id = p_empresa and data = p_data;
  if p_tipo is not null then
    insert into public.calendario_excecoes (empresa_id, data, tipo, abre, fecha, motivo)
    values (p_empresa, p_data, p_tipo, p_abre, p_fecha, nullif(btrim(coalesce(p_motivo, '')), ''));
  end if;
  perform app.registrar_auditoria(p_empresa, 'calendario.excecao', 'data', p_data::text, null,
    jsonb_build_object('tipo', p_tipo, 'abre', p_abre, 'fecha', p_fecha, 'motivo', p_motivo));
end;
$$;

-- Escala da semana de um vendedor: [{"dia":1,"entrada":"07:00","saida":"18:00","intervalos":[{"inicio":"11:45","fim":"13:15"}]}]
-- Lista vazia = vendedor segue o expediente da empresa.
create or replace function public.salvar_escala(p_membro uuid, p_dias jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
begin
  select m.empresa_id into v_empresa from public.membros m where m.id = p_membro and m.papel = 'vendedor';
  if v_empresa is null then
    raise exception 'Vendedor não encontrado.' using errcode = '22023';
  end if;
  perform app.exigir_admin(v_empresa);
  if jsonb_typeof(p_dias) is distinct from 'array' then
    raise exception 'Informe a lista de dias.' using errcode = '22023';
  end if;
  delete from public.escala_intervalos where membro_id = p_membro;
  delete from public.escalas where membro_id = p_membro;
  insert into public.escalas (membro_id, empresa_id, dia_semana, entrada, saida)
  select p_membro, v_empresa, (d ->> 'dia')::smallint, (d ->> 'entrada')::time, (d ->> 'saida')::time
  from jsonb_array_elements(p_dias) d;
  insert into public.escala_intervalos (membro_id, empresa_id, dia_semana, inicio, fim)
  select p_membro, v_empresa, (d ->> 'dia')::smallint, (i ->> 'inicio')::time, (i ->> 'fim')::time
  from jsonb_array_elements(p_dias) d, jsonb_array_elements(coalesce(d -> 'intervalos', '[]')) i;
  perform app.registrar_auditoria(v_empresa, 'escala.salvar', 'membro', p_membro::text, null, p_dias);
end;
$$;

create or replace function public.salvar_excecao_escala(p_membro uuid, p_tipo text, p_inicio date, p_fim date, p_entrada time default null, p_saida time default null, p_motivo text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_id uuid;
begin
  select m.empresa_id into v_empresa from public.membros m where m.id = p_membro and m.papel = 'vendedor';
  if v_empresa is null then
    raise exception 'Vendedor não encontrado.' using errcode = '22023';
  end if;
  perform app.exigir_admin(v_empresa);
  insert into public.escala_excecoes (membro_id, empresa_id, tipo, data_inicio, data_fim, entrada, saida, motivo)
  values (p_membro, v_empresa, p_tipo, p_inicio, p_fim, p_entrada, p_saida, nullif(btrim(coalesce(p_motivo, '')), ''))
  returning id into v_id;
  perform app.registrar_auditoria(v_empresa, 'escala.excecao.criar', 'membro', p_membro::text, null,
    jsonb_build_object('tipo', p_tipo, 'inicio', p_inicio, 'fim', p_fim, 'motivo', p_motivo));
  return v_id;
end;
$$;

create or replace function public.remover_excecao_escala(p_excecao uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.escala_excecoes;
begin
  select * into v from public.escala_excecoes where id = p_excecao;
  if v.id is null then
    raise exception 'Exceção não encontrada.' using errcode = '22023';
  end if;
  perform app.exigir_admin(v.empresa_id);
  delete from public.escala_excecoes where id = p_excecao;
  perform app.registrar_auditoria(v.empresa_id, 'escala.excecao.remover', 'membro', v.membro_id::text, to_jsonb(v), null);
end;
$$;

create or replace function public.configurar_distribuicao(p_empresa uuid, p_capacidade_padrao int, p_prazo_resposta_seg int, p_carteira_ativa boolean, p_permitir_puxar_fila boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_antes jsonb;
begin
  perform app.exigir_admin(p_empresa);
  select jsonb_build_object('capacidade_padrao', e.capacidade_padrao, 'prazo_resposta_seg', e.prazo_resposta_seg,
                            'carteira_ativa', e.carteira_ativa, 'permitir_puxar_fila', e.permitir_puxar_fila)
  into v_antes from public.empresas e where e.id = p_empresa;
  update public.empresas
  set capacidade_padrao = p_capacidade_padrao, prazo_resposta_seg = p_prazo_resposta_seg,
      carteira_ativa = p_carteira_ativa, permitir_puxar_fila = p_permitir_puxar_fila
  where id = p_empresa;
  perform app.registrar_auditoria(p_empresa, 'distribuicao.configurar', 'empresa', p_empresa::text, v_antes,
    jsonb_build_object('capacidade_padrao', p_capacidade_padrao, 'prazo_resposta_seg', p_prazo_resposta_seg,
                       'carteira_ativa', p_carteira_ativa, 'permitir_puxar_fila', p_permitir_puxar_fila));
end;
$$;

create or replace function public.definir_capacidade_membro(p_membro uuid, p_capacidade int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_antes int;
begin
  select m.empresa_id, m.capacidade into v_empresa, v_antes from public.membros m where m.id = p_membro;
  if v_empresa is null then
    raise exception 'Membro não encontrado.' using errcode = '22023';
  end if;
  perform app.exigir_admin(v_empresa);
  update public.membros set capacidade = p_capacidade where id = p_membro;
  perform app.registrar_auditoria(v_empresa, 'membro.capacidade', 'membro', p_membro::text,
    jsonb_build_object('capacidade', v_antes), jsonb_build_object('capacidade', p_capacidade));
end;
$$;

-- Presença do próprio vendedor: 'disponivel' | 'externo' | 'pausa' | 'offline'.
create or replace function public.definir_presenca(p_empresa uuid, p_estado text, p_pausa_min int default null, p_motivo text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membro uuid;
begin
  select m.id into v_membro from public.membros m
  join public.empresas e on e.id = m.empresa_id and e.ativa
  where m.empresa_id = p_empresa and m.usuario_id = (select auth.uid()) and m.ativo and m.papel = 'vendedor';
  if v_membro is null then
    raise exception 'Apenas vendedores ativos da empresa têm presença.' using errcode = '42501';
  end if;
  if p_estado not in ('disponivel', 'externo', 'pausa', 'offline') then
    raise exception 'Estado inválido: %', p_estado using errcode = '22023';
  end if;
  insert into public.presencas (membro_id, empresa_id, online, modo, pausa_ate, pausa_motivo, ultimo_sinal_em, atualizado_em)
  values (v_membro, p_empresa, p_estado <> 'offline',
          case when p_estado = 'externo' then 'externo' else 'disponivel' end,
          case when p_estado = 'pausa' then now() + make_interval(mins => greatest(coalesce(p_pausa_min, 15), 1)) end,
          case when p_estado = 'pausa' then left(p_motivo, 80) end,
          now(), now())
  on conflict (membro_id) do update
  set online = excluded.online,
      modo = case when p_estado in ('disponivel', 'externo') then excluded.modo else public.presencas.modo end,
      pausa_ate = excluded.pausa_ate,
      pausa_motivo = excluded.pausa_motivo,
      ultimo_sinal_em = excluded.ultimo_sinal_em,
      atualizado_em = now();
  return (select to_jsonb(p) - 'empresa_id' from public.presencas p where p.membro_id = v_membro);
end;
$$;

-- Sinal do app aberto (a cada ~30 s). Sem sinal por 90 s = offline para a distribuição.
create or replace function public.sinal_presenca(p_empresa uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.presencas p
  set ultimo_sinal_em = now()
  from public.membros m
  where p.membro_id = m.id and m.empresa_id = p_empresa and m.usuario_id = (select auth.uid()) and m.ativo and p.online;
$$;

revoke all on function public.salvar_expediente(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.salvar_feriado(uuid, text, int, int, int) from public, anon, authenticated;
revoke all on function public.remover_feriado(uuid) from public, anon, authenticated;
revoke all on function public.salvar_excecao_calendario(uuid, date, text, time, time, text) from public, anon, authenticated;
revoke all on function public.salvar_escala(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.salvar_excecao_escala(uuid, text, date, date, time, time, text) from public, anon, authenticated;
revoke all on function public.remover_excecao_escala(uuid) from public, anon, authenticated;
revoke all on function public.configurar_distribuicao(uuid, int, int, boolean, boolean) from public, anon, authenticated;
revoke all on function public.definir_capacidade_membro(uuid, int) from public, anon, authenticated;
revoke all on function public.definir_presenca(uuid, text, int, text) from public, anon, authenticated;
revoke all on function public.sinal_presenca(uuid) from public, anon, authenticated;
