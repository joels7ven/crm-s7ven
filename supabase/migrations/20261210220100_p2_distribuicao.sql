-- P2 · Atendimentos, distribuição, fila, prazo de primeira resposta e transferência.
-- Regras: R-20 a R-27, R-31, R-34, R-40, R-42, R-72, R-73, R-74.
-- Quem chama `encaminhar_atendimento` é a IA (P4) pela chave secreta. Até lá, só os testes.
-- O relógio (pg_cron) chama `processar_prazos` a cada minuto: migration separada, ligada na ativação.

alter table public.empresas
  add column if not exists atraso_abertura_min integer not null default 5 check (atraso_abertura_min between 0 and 120);
comment on column public.empresas.atraso_abertura_min is 'Minutos depois da abertura para começar a distribuir (EP: 07:00 + 5 = 07:05, R-26).';

alter table public.contatos
  add column if not exists dono_membro_id uuid references public.membros (id) on delete set null;
comment on column public.contatos.dono_membro_id is 'Carteira: vendedor dono do contato (R-22, R-33).';
create index if not exists contatos_dono_idx on public.contatos (dono_membro_id) where dono_membro_id is not null;

-- ---------------------------------------------------------------------------
-- Tabelas
-- ---------------------------------------------------------------------------
create table public.atendimentos (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  conversa_id uuid not null references public.conversas (id) on delete restrict,
  contato_id uuid not null references public.contatos (id) on delete restrict,
  status text not null default 'fila'
    check (status in ('fila', 'fora_expediente', 'em_atendimento', 'aguardando_cliente', 'finalizado')),
  prioridade smallint not null default 0 check (prioridade between 0 and 100),
  chegou_em timestamptz not null,
  responsavel_id uuid references public.membros (id) on delete restrict,
  vendedor_anterior_id uuid references public.membros (id) on delete set null,
  versao integer not null default 0,
  atribuido_em timestamptz,
  prazo_resposta_em timestamptz,
  resposta_atribuicao_em timestamptz,
  primeira_resposta_em timestamptz,
  resumo jsonb,
  finalizado_em timestamptz,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  check (
    (status in ('fila', 'fora_expediente') and responsavel_id is null)
    or (status in ('em_atendimento', 'aguardando_cliente') and responsavel_id is not null)
    or status = 'finalizado'
  )
);
comment on table public.atendimentos is 'Um assunto do cliente dentro da conversa: fila → vendedor → finalizado. Um aberto por conversa.';
comment on column public.atendimentos.versao is 'Sobe a cada atribuição, transferência ou encerramento. Ações do vendedor mandam a versão que viram (R-24).';
comment on column public.atendimentos.resposta_atribuicao_em is 'Primeira resposta humana nesta atribuição. Vazia depois do prazo = atraso (R-25).';
create unique index atendimentos_um_aberto_uq on public.atendimentos (conversa_id) where status <> 'finalizado';
create index atendimentos_fila_idx on public.atendimentos (empresa_id, prioridade desc, chegou_em) where status in ('fila', 'fora_expediente');
create index atendimentos_responsavel_idx on public.atendimentos (responsavel_id) where responsavel_id is not null;
create index atendimentos_prazo_idx on public.atendimentos (prazo_resposta_em) where status = 'em_atendimento' and resposta_atribuicao_em is null;
create index atendimentos_contato_idx on public.atendimentos (contato_id);
create index atendimentos_anterior_idx on public.atendimentos (vendedor_anterior_id) where vendedor_anterior_id is not null;

create trigger atendimentos_atualizado_em
before update on public.atendimentos
for each row execute function app.tocar_atualizado_em();

create table public.atribuicoes (
  id bigint generated always as identity primary key,
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  atendimento_id uuid not null references public.atendimentos (id) on delete cascade,
  de_membro_id uuid references public.membros (id) on delete set null,
  para_membro_id uuid references public.membros (id) on delete set null,
  motivo text not null check (motivo in ('carteira', 'anterior', 'rodizio', 'puxou_fila', 'transferencia', 'atraso', 'devolvido_fila', 'finalizado')),
  versao integer not null,
  ator_id uuid references auth.users (id) on delete set null,
  criado_em timestamptz not null default now()
);
comment on table public.atribuicoes is 'Histórico de quem recebeu, transferiu ou encerrou cada atendimento.';
create index atribuicoes_atendimento_idx on public.atribuicoes (atendimento_id, id);
create index atribuicoes_para_idx on public.atribuicoes (para_membro_id) where para_membro_id is not null;
create index atribuicoes_de_idx on public.atribuicoes (de_membro_id) where de_membro_id is not null;
create index atribuicoes_empresa_idx on public.atribuicoes (empresa_id, criado_em desc);
create index atribuicoes_ator_idx on public.atribuicoes (ator_id) where ator_id is not null;

create table public.distribuicao_ponteiro (
  empresa_id uuid primary key references public.empresas (id) on delete cascade,
  ultimo_membro_id uuid references public.membros (id) on delete set null,
  atualizado_em timestamptz not null default now()
);
comment on table public.distribuicao_ponteiro is 'Rodízio persistente: último vendedor escolhido por desempate (R-22, R-23).';
create index distribuicao_ponteiro_membro_idx on public.distribuicao_ponteiro (ultimo_membro_id);

create table public.alertas (
  id bigint generated always as identity primary key,
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  tipo text not null check (tipo in ('atraso_primeira_resposta')),
  chave text not null unique,
  atendimento_id uuid references public.atendimentos (id) on delete cascade,
  membro_id uuid references public.membros (id) on delete set null,
  detalhes jsonb not null default '{}',
  criado_em timestamptz not null default now(),
  lido_em timestamptz
);
comment on table public.alertas is 'Alertas à gestão. A chave única impede alerta repetido (R-34).';
create index alertas_empresa_idx on public.alertas (empresa_id, criado_em desc);
create index alertas_atendimento_idx on public.alertas (atendimento_id);
create index alertas_membro_idx on public.alertas (membro_id);

alter table public.atendimentos enable row level security;
alter table public.atribuicoes enable row level security;
alter table public.distribuicao_ponteiro enable row level security;
alter table public.alertas enable row level security;

revoke all on public.atendimentos, public.atribuicoes, public.distribuicao_ponteiro, public.alertas from anon, authenticated;
grant select on public.atendimentos, public.atribuicoes, public.alertas to authenticated;
-- distribuicao_ponteiro: ninguém lê pela API.

-- ---------------------------------------------------------------------------
-- Visibilidade do vendedor (R-42): conversas que estão ou estiveram com ele e, se a empresa permitir, a fila.
-- ---------------------------------------------------------------------------
create or replace function app.conversas_do_vendedor()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  with eu as (select app.meus_membros() as id)
  select a.conversa_id from public.atendimentos a where a.responsavel_id in (select id from eu)
  union
  select a.conversa_id from public.atribuicoes t join public.atendimentos a on a.id = t.atendimento_id
  where t.para_membro_id in (select id from eu)
  union
  select a.conversa_id from public.atendimentos a join public.empresas e on e.id = a.empresa_id
  where e.permitir_puxar_fila and a.status in ('fila', 'fora_expediente')
    and a.empresa_id = any (array(select app.empresas_com_papel(array['vendedor'])));
$$;

create or replace function app.contatos_do_vendedor()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select c.contato_id from public.conversas c where c.id in (select app.conversas_do_vendedor())
  union
  select ct.id from public.contatos ct where ct.dono_membro_id in (select app.meus_membros());
$$;

revoke all on function app.conversas_do_vendedor() from public, anon;
revoke all on function app.contatos_do_vendedor() from public, anon;
grant execute on function app.conversas_do_vendedor() to authenticated;
grant execute on function app.contatos_do_vendedor() to authenticated;

create policy atendimentos_ler on public.atendimentos for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or conversa_id = any (array(select app.conversas_do_vendedor()))
);

create policy atribuicoes_ler on public.atribuicoes for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or para_membro_id = any (array(select app.meus_membros()))
  or de_membro_id = any (array(select app.meus_membros()))
);

create policy alertas_ler on public.alertas for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))));

-- Conteúdo do cliente: admin/gestor (P1) + vendedor nas conversas dele (P2). A plataforma continua sem ler (R-03).
drop policy if exists contatos_ler on public.contatos;
create policy contatos_ler on public.contatos for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or id = any (array(select app.contatos_do_vendedor()))
);

drop policy if exists conversas_ler on public.conversas;
create policy conversas_ler on public.conversas for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or id = any (array(select app.conversas_do_vendedor()))
);

drop policy if exists mensagens_ler on public.mensagens;
create policy mensagens_ler on public.mensagens for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or conversa_id = any (array(select app.conversas_do_vendedor()))
);

-- ---------------------------------------------------------------------------
-- Núcleo da distribuição (interno)
-- ---------------------------------------------------------------------------

-- A empresa está distribuindo agora? Aberta e já passou o atraso da abertura (R-26).
create or replace function app.loja_distribuindo(p_empresa uuid, p_momento timestamptz)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(s.aberta and p_momento >= s.abre_em + make_interval(mins => e.atraso_abertura_min), false)
  from public.empresas e
  cross join lateral public.status_expediente(e.id, p_momento) s
  where e.id = p_empresa;
$$;

-- Vendedores elegíveis agora (R-20): online com sinal recente, sem pausa, na escala e abaixo da capacidade.
-- O modo (disponivel/externo) volta junto: quem decide o que cada modo recebe é a escolha.
create or replace function app.candidatos(p_empresa uuid, p_momento timestamptz)
returns table (membro_id uuid, carga integer, modo text)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, coalesce(c.n, 0)::integer, p.modo
  from public.membros m
  join public.empresas e on e.id = m.empresa_id and e.ativa
  join public.presencas p on p.membro_id = m.id
  left join lateral (
    select count(*) as n from public.atendimentos a
    where a.responsavel_id = m.id and a.status = 'em_atendimento'
  ) c on true
  where m.empresa_id = p_empresa
    and m.ativo
    and m.papel = 'vendedor'
    and p.online
    and p.ultimo_sinal_em >= p_momento - interval '90 seconds'
    and (p.pausa_ate is null or p.pausa_ate <= p_momento)
    and app.em_escala(m.id, p_momento at time zone e.fuso)
    and coalesce(c.n, 0) < coalesce(m.capacidade, e.capacidade_padrao);
$$;

-- Ordem R-22: dono (carteira) → anterior → menor carga + rodízio. Externo só recebe as duas primeiras (R-27).
create or replace function app.escolher_vendedor(p_atendimento uuid, p_evitar uuid, p_momento timestamptz, out membro_id uuid, out motivo text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_anterior uuid;
  v_dono uuid;
  v_carteira boolean;
begin
  select a.empresa_id, a.vendedor_anterior_id, ct.dono_membro_id, e.carteira_ativa
  into v_empresa, v_anterior, v_dono, v_carteira
  from public.atendimentos a
  join public.contatos ct on ct.id = a.contato_id
  join public.empresas e on e.id = a.empresa_id
  where a.id = p_atendimento;

  if v_empresa is null or not app.loja_distribuindo(v_empresa, p_momento) then
    return;
  end if;

  if v_carteira and v_dono is not null and v_dono is distinct from p_evitar
     and exists (select 1 from app.candidatos(v_empresa, p_momento) c where c.membro_id = v_dono) then
    membro_id := v_dono;
    motivo := 'carteira';
    return;
  end if;

  if v_anterior is not null and v_anterior is distinct from p_evitar
     and exists (select 1 from app.candidatos(v_empresa, p_momento) c where c.membro_id = v_anterior) then
    membro_id := v_anterior;
    motivo := 'anterior';
    return;
  end if;

  select c.membro_id into membro_id
  from app.candidatos(v_empresa, p_momento) c
  left join public.distribuicao_ponteiro dp on dp.empresa_id = v_empresa
  where c.modo = 'disponivel' and c.membro_id is distinct from p_evitar
  order by c.carga,
           case when dp.ultimo_membro_id is null or c.membro_id > dp.ultimo_membro_id then 0 else 1 end,
           c.membro_id
  limit 1;
  if membro_id is not null then
    motivo := 'rodizio';
  end if;
end;
$$;

-- Entrega o atendimento a um vendedor numa transação só (R-24). Só o rodízio avança o ponteiro (R-23).
create or replace function app.atribuir(p_atendimento uuid, p_membro uuid, p_motivo text, p_momento timestamptz)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_de uuid;
  v_empresa uuid;
  v_versao integer;
begin
  select a.responsavel_id, a.empresa_id into v_de, v_empresa from public.atendimentos a where a.id = p_atendimento;

  update public.atendimentos a
  set responsavel_id = p_membro,
      status = 'em_atendimento',
      versao = a.versao + 1,
      atribuido_em = p_momento,
      prazo_resposta_em = p_momento + make_interval(secs => e.prazo_resposta_seg),
      resposta_atribuicao_em = null
  from public.empresas e
  where a.id = p_atendimento and e.id = a.empresa_id
  returning a.versao into v_versao;

  insert into public.atribuicoes (empresa_id, atendimento_id, de_membro_id, para_membro_id, motivo, versao, ator_id)
  values (v_empresa, p_atendimento, v_de, p_membro, p_motivo, v_versao, (select auth.uid()));

  if p_motivo = 'rodizio' then
    insert into public.distribuicao_ponteiro (empresa_id, ultimo_membro_id, atualizado_em)
    values (v_empresa, p_membro, now())
    on conflict (empresa_id) do update set ultimo_membro_id = excluded.ultimo_membro_id, atualizado_em = now();
  end if;
  return v_versao;
end;
$$;

create or replace function app.travar_empresa(p_empresa uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('distribuicao|' || p_empresa::text, 0));
$$;

-- Tenta distribuir um atendimento que está na fila. Devolve o vendedor ou null (fica na fila).
create or replace function app.distribuir(p_atendimento uuid, p_momento timestamptz)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_status text;
  v_resp uuid;
  v_escolha record;
begin
  select a.empresa_id into v_empresa from public.atendimentos a where a.id = p_atendimento;
  if v_empresa is null then
    return null;
  end if;
  perform app.travar_empresa(v_empresa);

  select a.status, a.responsavel_id into v_status, v_resp from public.atendimentos a where a.id = p_atendimento for update;
  if v_status not in ('fila', 'fora_expediente') then
    return v_resp;
  end if;

  if not app.loja_distribuindo(v_empresa, p_momento) then
    update public.atendimentos set status = 'fora_expediente' where id = p_atendimento and status <> 'fora_expediente';
    return null;
  end if;

  select * into v_escolha from app.escolher_vendedor(p_atendimento, null, p_momento);
  if v_escolha.membro_id is null then
    update public.atendimentos set status = 'fila' where id = p_atendimento and status <> 'fila';
    return null;
  end if;
  perform app.atribuir(p_atendimento, v_escolha.membro_id, v_escolha.motivo, p_momento);
  return v_escolha.membro_id;
end;
$$;

-- Distribui a fila da empresa por prioridade e hora de chegada (R-22, item 4).
create or replace function app.distribuir_fila(p_empresa uuid, p_momento timestamptz)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_n integer := 0;
begin
  if not app.loja_distribuindo(p_empresa, p_momento) then
    return 0;
  end if;
  for v_id in
    select a.id from public.atendimentos a
    where a.empresa_id = p_empresa and a.status in ('fila', 'fora_expediente')
    order by a.prioridade desc, a.chegou_em, a.id
  loop
    if app.distribuir(v_id, p_momento) is not null then
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end;
$$;

-- Primeira resposta humana (chamada pelo envio da P3). Resposta da IA não passa por aqui (R-25).
create or replace function app.registrar_resposta_humana(p_atendimento uuid, p_momento timestamptz default now())
returns void
language sql
security definer
set search_path = ''
as $$
  update public.atendimentos
  set resposta_atribuicao_em = coalesce(resposta_atribuicao_em, p_momento),
      primeira_resposta_em = coalesce(primeira_resposta_em, p_momento)
  where id = p_atendimento and status in ('em_atendimento', 'aguardando_cliente');
$$;

revoke all on function app.loja_distribuindo(uuid, timestamptz) from public, anon, authenticated;
revoke all on function app.candidatos(uuid, timestamptz) from public, anon, authenticated;
revoke all on function app.escolher_vendedor(uuid, uuid, timestamptz) from public, anon, authenticated;
revoke all on function app.atribuir(uuid, uuid, text, timestamptz) from public, anon, authenticated;
revoke all on function app.travar_empresa(uuid) from public, anon, authenticated;
revoke all on function app.distribuir(uuid, timestamptz) from public, anon, authenticated;
revoke all on function app.distribuir_fila(uuid, timestamptz) from public, anon, authenticated;
revoke all on function app.registrar_resposta_humana(uuid, timestamptz) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Entrada (IA → humano) e relógio: só service_role
-- ---------------------------------------------------------------------------

-- Abre (ou devolve o já aberto) atendimento da conversa e tenta distribuir. Idempotente.
create or replace function public.encaminhar_atendimento(
  p_conversa uuid, p_resumo jsonb default null, p_prioridade integer default 0, p_momento timestamptz default now()
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_conversa public.conversas;
  v_id uuid;
  v_repetido boolean := false;
  v_anterior uuid;
  v_a public.atendimentos;
begin
  select * into v_conversa from public.conversas where id = p_conversa;
  if v_conversa.id is null then
    raise exception 'Conversa não encontrada.' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('encaminhar|' || p_conversa::text, 0));

  select a.id into v_id from public.atendimentos a where a.conversa_id = p_conversa and a.status <> 'finalizado';
  if v_id is not null then
    v_repetido := true;
    update public.atendimentos set resumo = coalesce(p_resumo, resumo) where id = v_id;
  else
    select a.responsavel_id into v_anterior from public.atendimentos a
    where a.conversa_id = p_conversa and a.status = 'finalizado' and a.responsavel_id is not null
    order by a.finalizado_em desc nulls last limit 1;

    insert into public.atendimentos (empresa_id, conversa_id, contato_id, status, prioridade, chegou_em, vendedor_anterior_id, resumo)
    values (v_conversa.empresa_id, p_conversa, v_conversa.contato_id, 'fila', greatest(least(coalesce(p_prioridade, 0), 100), 0),
            p_momento, v_anterior, p_resumo)
    returning id into v_id;
    perform app.distribuir(v_id, p_momento);
  end if;

  select * into v_a from public.atendimentos where id = v_id;
  return jsonb_build_object('atendimento_id', v_a.id, 'repetido', v_repetido, 'status', v_a.status,
                            'responsavel_id', v_a.responsavel_id, 'versao', v_a.versao);
end;
$$;

-- Relógio (a cada minuto): atrasos de primeira resposta e fila. Idempotente.
create or replace function public.processar_prazos(p_momento timestamptz default now())
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a record;
  v_at public.atendimentos;
  v_escolha record;
  v_alertas integer := 0;
  v_transferidos integer := 0;
  v_distribuidos integer := 0;
  v_n integer;
  v_empresa uuid;
begin
  -- 1) Atraso da primeira resposta (R-25): alerta uma vez por atribuição e transfere se houver outro elegível.
  for v_a in
    select a.id, a.empresa_id from public.atendimentos a
    where a.status = 'em_atendimento' and a.resposta_atribuicao_em is null and a.prazo_resposta_em <= p_momento
    order by a.prazo_resposta_em
  loop
    perform app.travar_empresa(v_a.empresa_id);
    select * into v_at
    from public.atendimentos a
    where a.id = v_a.id and a.status = 'em_atendimento' and a.resposta_atribuicao_em is null and a.prazo_resposta_em <= p_momento
    for update;
    continue when v_at.id is null;

    insert into public.alertas (empresa_id, tipo, chave, atendimento_id, membro_id, detalhes)
    values (v_at.empresa_id, 'atraso_primeira_resposta', 'atraso:' || v_at.id || ':v' || v_at.versao, v_at.id, v_at.responsavel_id,
            jsonb_build_object('prazo', v_at.prazo_resposta_em, 'versao', v_at.versao))
    on conflict (chave) do nothing;
    get diagnostics v_n = row_count;
    v_alertas := v_alertas + v_n;

    select * into v_escolha from app.escolher_vendedor(v_at.id, v_at.responsavel_id, p_momento);
    if v_escolha.membro_id is not null then
      update public.atendimentos set prioridade = least(prioridade + 1, 100) where id = v_at.id;
      perform app.atribuir(v_at.id, v_escolha.membro_id, 'atraso', p_momento);
      v_transferidos := v_transferidos + 1;
    end if;
  end loop;

  -- 2) Fila e fora do expediente (R-26).
  for v_empresa in
    select distinct a.empresa_id from public.atendimentos a where a.status in ('fila', 'fora_expediente')
  loop
    v_distribuidos := v_distribuidos + app.distribuir_fila(v_empresa, p_momento);
  end loop;

  return jsonb_build_object('alertas', v_alertas, 'transferidos', v_transferidos, 'distribuidos', v_distribuidos);
end;
$$;

revoke all on function public.encaminhar_atendimento(uuid, jsonb, integer, timestamptz) from public, anon, authenticated;
revoke all on function public.processar_prazos(timestamptz) from public, anon, authenticated;
grant execute on function public.encaminhar_atendimento(uuid, jsonb, integer, timestamptz) to service_role;
grant execute on function public.processar_prazos(timestamptz) to service_role;

-- ---------------------------------------------------------------------------
-- Ações do painel (REVOKE até o deploy, R-74)
-- ---------------------------------------------------------------------------

-- Situação do expediente para a tela (qualquer membro da empresa).
create or replace function public.expediente_agora(p_empresa uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v record;
begin
  if not (app.eh_membro(p_empresa) or app.eh_plataforma()) then
    raise exception 'Sem acesso a esta empresa.' using errcode = '42501';
  end if;
  select * into v from public.status_expediente(p_empresa, now());
  return to_jsonb(v) || jsonb_build_object('distribuindo', app.loja_distribuindo(p_empresa, now()));
end;
$$;

-- Transferir: o responsável ou admin/gestor. Sem destino = próximo elegível (ou volta para a fila).
create or replace function public.transferir_atendimento(p_atendimento uuid, p_versao integer, p_para uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a public.atendimentos;
  v_gestao boolean;
  v_escolha record;
  v_versao integer;
begin
  select * into v_a from public.atendimentos where id = p_atendimento;
  if v_a.id is null then
    raise exception 'Atendimento não encontrado.' using errcode = '22023';
  end if;
  v_gestao := app.tem_papel(v_a.empresa_id, array['admin', 'gestor']);
  if not (v_gestao or v_a.responsavel_id = any (array(select app.meus_membros()))) then
    raise exception 'Só o responsável ou a gestão podem transferir este atendimento.' using errcode = '42501';
  end if;

  perform app.travar_empresa(v_a.empresa_id);
  select * into v_a from public.atendimentos where id = p_atendimento for update;
  if v_a.status = 'finalizado' then
    raise exception 'Atendimento já encerrado.' using errcode = '22023';
  end if;
  if v_a.versao <> p_versao then
    raise exception 'Este atendimento mudou enquanto você olhava. Atualize a tela.' using errcode = '40001';
  end if;
  if v_a.status in ('fila', 'fora_expediente') and not v_gestao then
    raise exception 'Atendimento na fila.' using errcode = '42501';
  end if;

  if p_para is not null then
    if not exists (select 1 from public.membros m
                   where m.id = p_para and m.empresa_id = v_a.empresa_id and m.ativo and m.papel = 'vendedor') then
      raise exception 'Destino precisa ser um vendedor ativo da empresa.' using errcode = '22023';
    end if;
    if p_para = v_a.responsavel_id then
      raise exception 'O atendimento já está com este vendedor.' using errcode = '22023';
    end if;
    v_versao := app.atribuir(p_atendimento, p_para, 'transferencia', now());
  else
    select * into v_escolha from app.escolher_vendedor(p_atendimento, v_a.responsavel_id, now());
    if v_escolha.membro_id is not null then
      v_versao := app.atribuir(p_atendimento, v_escolha.membro_id, 'transferencia', now());
    else
      update public.atendimentos
      set status = case when app.loja_distribuindo(empresa_id, now()) then 'fila' else 'fora_expediente' end,
          responsavel_id = null, versao = versao + 1, atribuido_em = null, prazo_resposta_em = null,
          resposta_atribuicao_em = null
      where id = p_atendimento
      returning versao into v_versao;
      insert into public.atribuicoes (empresa_id, atendimento_id, de_membro_id, para_membro_id, motivo, versao, ator_id)
      values (v_a.empresa_id, p_atendimento, v_a.responsavel_id, null, 'devolvido_fila', v_versao, (select auth.uid()));
    end if;
  end if;

  select * into v_a from public.atendimentos where id = p_atendimento;
  return jsonb_build_object('status', v_a.status, 'responsavel_id', v_a.responsavel_id, 'versao', v_a.versao);
end;
$$;

-- Puxar o próximo da fila (só se a empresa permitir e o vendedor estiver elegível).
create or replace function public.puxar_da_fila(p_empresa uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membro uuid;
  v_id uuid;
  v_versao integer;
begin
  select m.id into v_membro from public.membros m
  where m.empresa_id = p_empresa and m.usuario_id = (select auth.uid()) and m.ativo and m.papel = 'vendedor';
  if v_membro is null then
    raise exception 'Apenas vendedores ativos puxam da fila.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.empresas e where e.id = p_empresa and e.permitir_puxar_fila) then
    raise exception 'A empresa não permite puxar da fila.' using errcode = '42501';
  end if;

  perform app.travar_empresa(p_empresa);
  if not app.loja_distribuindo(p_empresa, now())
     or not exists (select 1 from app.candidatos(p_empresa, now()) c where c.membro_id = v_membro) then
    raise exception 'Você não está disponível agora (fora da escala, em pausa, offline ou sem vaga).' using errcode = '22023';
  end if;

  select a.id into v_id from public.atendimentos a
  where a.empresa_id = p_empresa and a.status in ('fila', 'fora_expediente')
  order by a.prioridade desc, a.chegou_em, a.id
  limit 1
  for update skip locked;
  if v_id is null then
    return jsonb_build_object('atendimento_id', null);
  end if;
  v_versao := app.atribuir(v_id, v_membro, 'puxou_fila', now());
  return jsonb_build_object('atendimento_id', v_id, 'versao', v_versao);
end;
$$;

-- Encerrar: libera a vaga uma única vez (R-31) e já tenta distribuir a fila.
create or replace function public.finalizar_atendimento(p_atendimento uuid, p_versao integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a public.atendimentos;
begin
  select * into v_a from public.atendimentos where id = p_atendimento;
  if v_a.id is null then
    raise exception 'Atendimento não encontrado.' using errcode = '22023';
  end if;
  if not (app.tem_papel(v_a.empresa_id, array['admin', 'gestor']) or v_a.responsavel_id = any (array(select app.meus_membros()))) then
    raise exception 'Só o responsável ou a gestão podem encerrar este atendimento.' using errcode = '42501';
  end if;

  perform app.travar_empresa(v_a.empresa_id);
  select * into v_a from public.atendimentos where id = p_atendimento for update;
  if v_a.status = 'finalizado' then
    return jsonb_build_object('status', 'finalizado', 'versao', v_a.versao, 'repetido', true);
  end if;
  if v_a.versao <> p_versao then
    raise exception 'Este atendimento mudou enquanto você olhava. Atualize a tela.' using errcode = '40001';
  end if;

  update public.atendimentos
  set status = 'finalizado', finalizado_em = now(), versao = versao + 1, prazo_resposta_em = null
  where id = p_atendimento
  returning * into v_a;
  insert into public.atribuicoes (empresa_id, atendimento_id, de_membro_id, para_membro_id, motivo, versao, ator_id)
  values (v_a.empresa_id, p_atendimento, v_a.responsavel_id, null, 'finalizado', v_a.versao, (select auth.uid()));

  perform app.distribuir_fila(v_a.empresa_id, now());
  return jsonb_build_object('status', 'finalizado', 'versao', v_a.versao, 'repetido', false);
end;
$$;

-- Marcar alerta como lido (gestão).
create or replace function public.marcar_alerta_lido(p_alerta bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
begin
  select a.empresa_id into v_empresa from public.alertas a where a.id = p_alerta;
  if v_empresa is null or not app.tem_papel(v_empresa, array['admin', 'gestor']) then
    raise exception 'Alerta não encontrado.' using errcode = '42501';
  end if;
  update public.alertas set lido_em = coalesce(lido_em, now()) where id = p_alerta;
end;
$$;

revoke all on function public.expediente_agora(uuid) from public, anon, authenticated;
revoke all on function public.transferir_atendimento(uuid, integer, uuid) from public, anon, authenticated;
revoke all on function public.puxar_da_fila(uuid) from public, anon, authenticated;
revoke all on function public.finalizar_atendimento(uuid, integer) from public, anon, authenticated;
revoke all on function public.marcar_alerta_lido(bigint) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Mídia (vendedor lê a das conversas dele) e Realtime
-- ---------------------------------------------------------------------------
do $$
begin
  if to_regclass('storage.objects') is not null then
    execute $p$drop policy if exists midia_ler on storage.objects$p$;
    execute $p$
      create policy midia_ler on storage.objects
      for select to authenticated
      using (
        bucket_id = 'midia'
        and (
          (storage.foldername(name))[1] = any (array(select e::text from app.empresas_com_papel(array['admin', 'gestor']) e))
          or (storage.foldername(name))[2] = any (array(select c::text from app.conversas_do_vendedor() c))
        )
      )
    $p$;
  end if;

  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'atendimentos') then
      execute 'alter publication supabase_realtime add table public.atendimentos';
    end if;
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'presencas') then
      execute 'alter publication supabase_realtime add table public.presencas';
    end if;
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'alertas') then
      execute 'alter publication supabase_realtime add table public.alertas';
    end if;
  end if;
end $$;
