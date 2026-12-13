-- P3 · Push persistente. R-01, R-04, R-34, R-70, R-72 a R-74.
create table public.push_inscricoes (
  id uuid primary key default gen_random_uuid(),
  usuario_id uuid not null references auth.users(id) on delete cascade,
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  aparelho uuid not null,
  endpoint text not null unique check (length(endpoint) between 20 and 2048),
  p256dh text not null, auth text not null,
  criado_em timestamptz not null default now(), ultimo_uso_em timestamptz not null default now(),
  foco_ate timestamptz,
  unique(usuario_id, aparelho)
);
alter table public.push_inscricoes enable row level security;
revoke all on public.push_inscricoes from anon, authenticated;
grant select on public.push_inscricoes to authenticated;
create policy push_proprias on public.push_inscricoes for select to authenticated
using (usuario_id = (select auth.uid()) and empresa_id = any(array(select app.empresas_com_papel(array['admin','gestor','vendedor']))));

create table public.push_outbox (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  inscricao_id uuid not null references public.push_inscricoes(id) on delete cascade,
  evento text not null, tipo text not null, conversa_id uuid references public.conversas(id) on delete cascade,
  membro_id uuid references public.membros(id) on delete cascade,
  criado_em timestamptz not null default now(), disponivel_em timestamptz not null default now(),
  tentativas integer not null default 0, token uuid, concluido_em timestamptz, resultado text,
  unique(inscricao_id, evento)
);
alter table public.push_outbox enable row level security;
revoke all on public.push_outbox from anon, authenticated;
create index push_pendentes on public.push_outbox(disponivel_em) where concluido_em is null;

create function public.push_inscrever(p_empresa uuid, p_aparelho uuid, p_endpoint text, p_p256dh text, p_auth text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_usuario uuid := auth.uid();
begin
  if v_usuario is null or not app.tem_papel(p_empresa, array['admin','gestor','vendedor']) then
    raise exception 'Sem acesso à empresa.' using errcode = '42501';
  end if;
  -- Somente provedores conhecidos: impede SSRF pela edge function.
  if p_endpoint !~ '^https://(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+\.notify\.windows\.com|web\.push\.apple\.com)/[^[:space:]]+$'
     or p_p256dh !~ '^[A-Za-z0-9_-]{87}=?$' or p_auth !~ '^[A-Za-z0-9_-]{22}={0,2}$' then
    raise exception 'Inscrição de avisos inválida.' using errcode = '22023';
  end if;
  -- Outro usuário no mesmo navegador deve primeiro desinscrever ao sair.
  if exists(select 1 from public.push_inscricoes where endpoint = p_endpoint and usuario_id <> v_usuario) then
    raise exception 'Desative os avisos da conta anterior neste aparelho.' using errcode = '42501';
  end if;
  insert into public.push_inscricoes(usuario_id, empresa_id, aparelho, endpoint, p256dh, auth)
  values(v_usuario, p_empresa, p_aparelho, p_endpoint, p_p256dh, p_auth)
  on conflict(usuario_id, aparelho) do update set empresa_id = excluded.empresa_id, endpoint = excluded.endpoint,
    p256dh = excluded.p256dh, auth = excluded.auth, ultimo_uso_em = now()
  returning id into v_id;
  return v_id;
end $$;
create function public.push_desinscrever(p_aparelho uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.push_inscricoes where usuario_id = (select auth.uid()) and aparelho = p_aparelho;
$$;
create function public.push_foco(p_aparelho uuid, p_foco boolean) returns void
language sql security definer set search_path = '' as $$
  update public.push_inscricoes set foco_ate = case when p_foco then now() + interval '40 seconds' else null end,
    ultimo_uso_em = now() where usuario_id = (select auth.uid()) and aparelho = p_aparelho;
$$;

create function app.push_enfileirar(p_empresa uuid, p_evento text, p_tipo text, p_conversa uuid, p_membro uuid)
returns void language sql security definer set search_path = '' as $$
  insert into public.push_outbox(empresa_id, inscricao_id, evento, tipo, conversa_id, membro_id)
  select p_empresa, s.id, p_evento, p_tipo, p_conversa, p_membro
  from public.push_inscricoes s join public.membros m on m.usuario_id = s.usuario_id and m.empresa_id = p_empresa and m.ativo
  join public.empresas e on e.id = m.empresa_id and e.ativa
  where (case when p_membro is not null then m.id = p_membro else m.papel in ('admin','gestor') end)
  on conflict do nothing;
$$;

create function app.push_evento() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_conversa uuid; v_membro uuid; v_status text;
begin
  if tg_table_name = 'mensagens' then
    if new.origem <> 'cliente' or new.direcao <> 'entrada' then return new; end if;
    select responsavel_id, status into v_membro, v_status from public.atendimentos
      where conversa_id = new.conversa_id and status <> 'finalizado';
    if v_membro is not null or v_status in ('fila','fora_expediente') then
      perform app.push_enfileirar(new.empresa_id, 'mensagem:' || new.id, 'mensagem', new.conversa_id, v_membro);
    end if;
  elsif tg_table_name = 'atribuicoes' then
    if new.para_membro_id is not null then
      select conversa_id into v_conversa from public.atendimentos where id = new.atendimento_id;
      perform app.push_enfileirar(new.empresa_id, 'atribuicao:' || new.id, 'atribuicao', v_conversa, new.para_membro_id);
    end if;
  elsif tg_table_name = 'atendimentos' then
    if new.status in ('fila','fora_expediente') then
      perform app.push_enfileirar(new.empresa_id, 'fila:' || new.id, 'fila', new.conversa_id, null);
    end if;
  else
    select conversa_id into v_conversa from public.atendimentos where id = new.atendimento_id;
    v_conversa := coalesce(v_conversa, (new.detalhes->>'conversa_id')::uuid);
    perform app.push_enfileirar(new.empresa_id, 'alerta:' || new.id, new.tipo, v_conversa,
      case when new.tipo = 'mencao' then new.membro_id else null end);
  end if;
  return new;
end $$;
create trigger push_mensagem after insert on public.mensagens for each row execute function app.push_evento();
create trigger push_atribuicao after insert on public.atribuicoes for each row execute function app.push_evento();
create trigger push_fila after insert on public.atendimentos for each row execute function app.push_evento();
create trigger push_alerta after insert on public.alertas for each row execute function app.push_evento();

create function public.push_reivindicar() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r record; v_token uuid; v_saida jsonb := '[]'; v_valido boolean;
begin
  for r in select q.*, s.endpoint, s.p256dh, s.auth, s.usuario_id from public.push_outbox q
    join public.push_inscricoes s on s.id = q.inscricao_id
    where q.concluido_em is null and q.disponivel_em <= now()
    order by q.disponivel_em limit 50 for update of q skip locked
  loop
    select exists(select 1 from public.membros m join public.empresas e on e.id = m.empresa_id and e.ativa
      where m.usuario_id = r.usuario_id and m.empresa_id = r.empresa_id and m.ativo
      and (case when r.membro_id is null then m.papel in ('admin','gestor') else m.id = r.membro_id end)) into v_valido;
    if r.tipo in ('mensagem','atribuicao','fila') and r.conversa_id is not null then
      v_valido := v_valido and exists(select 1 from public.atendimentos a where a.conversa_id = r.conversa_id
        and a.status <> 'finalizado' and (case when r.membro_id is null then a.responsavel_id is null else a.responsavel_id = r.membro_id end));
    end if;
    if not v_valido then
      update public.push_outbox set concluido_em = now(), resultado = 'sem_acesso' where id = r.id;
    elsif exists(select 1 from public.push_inscricoes where usuario_id = r.usuario_id and foco_ate > now()) then
      update public.push_outbox set concluido_em = now(), resultado = 'em_foco' where id = r.id;
    else
      v_token := gen_random_uuid();
      update public.push_outbox set token = v_token, tentativas = tentativas + 1,
        disponivel_em = now() + interval '2 minutes' where id = r.id;
      v_saida := v_saida || jsonb_build_array(jsonb_build_object('id', r.id, 'token', v_token,
        'endpoint', r.endpoint, 'p256dh', r.p256dh, 'auth', r.auth, 'empresa_id', r.empresa_id, 'usuario_id', r.usuario_id,
        'conversa_id', r.conversa_id, 'tipo', r.tipo));
    end if;
  end loop;
  return v_saida;
end $$;
create function public.push_concluir(p_id uuid, p_token uuid, p_status integer) returns void
language plpgsql security definer set search_path = '' as $$
declare v_inscricao uuid;
begin
  select inscricao_id into v_inscricao from public.push_outbox where id = p_id and token = p_token and concluido_em is null for update;
  if v_inscricao is null then return; end if;
  if p_status in (404,410) then
    delete from public.push_inscricoes where id = v_inscricao;
  elsif p_status between 200 and 299 then
    update public.push_outbox set concluido_em = now(), resultado = 'aceito', token = null where id = p_id;
  else
    update public.push_outbox set token = null, resultado = 'falha_' || p_status,
      disponivel_em = now() + make_interval(secs => least(3600, 30 * power(2, least(tentativas,7))::int)) where id = p_id;
  end if;
end $$;
revoke all on function app.push_enfileirar(uuid,text,text,uuid,uuid), app.push_evento() from public, anon, authenticated;
revoke all on function public.push_inscrever(uuid,uuid,text,text,text), public.push_desinscrever(uuid), public.push_foco(uuid,boolean),
  public.push_reivindicar(), public.push_concluir(uuid,uuid,integer) from public, anon, authenticated;
grant execute on function public.push_reivindicar(), public.push_concluir(uuid,uuid,integer) to service_role;
