-- P1 · Espelho WAHA: canais, contatos, identidades, conversas, mensagens e eventos do canal.
-- Regras: R-01, R-03, R-04, R-07, R-10, R-11, R-12, R-14, R-72, R-73, R-74.
-- Escrita de mensagens só pela edge function `waha-entrada` (chave secreta, papel service_role).
-- Decisão da P1: a caixa espelho é lida por admin e gestor. O vendedor passa a ler as conversas
-- atribuídas a ele na P2 (distribuição).

-- ---------------------------------------------------------------------------
-- Ajudante de acesso: empresas onde o usuário tem um dos papéis.
-- Usado nas policies como `empresa_id = any (array(select ...))`, que é resolvido uma vez por consulta (R-73).
-- ---------------------------------------------------------------------------
create or replace function app.empresas_com_papel(p_papeis text[])
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select m.empresa_id
  from public.membros m
  join public.empresas e on e.id = m.empresa_id and e.ativa
  where m.usuario_id = (select auth.uid())
    and m.ativo
    and m.papel = any (p_papeis);
$$;
revoke all on function app.empresas_com_papel(text[]) from public, anon;
grant execute on function app.empresas_com_papel(text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- Tabelas
-- ---------------------------------------------------------------------------

create table public.canais (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  tipo text not null default 'waha' check (tipo in ('waha')),
  nome text not null check (length(btrim(nome)) between 2 and 80),
  sessao text not null check (length(btrim(sessao)) between 1 and 120),
  url_base text not null check (url_base ~ '^https://[^/\s]+$'),
  -- R-12: só o NOME do secret do Supabase; o valor nunca fica no banco.
  segredo_hmac_ref text not null check (segredo_hmac_ref ~ '^[A-Z][A-Z0-9_]{2,60}$'),
  segredo_api_ref text not null check (segredo_api_ref ~ '^[A-Z][A-Z0-9_]{2,60}$'),
  ativo boolean not null default true,
  status_sessao text,
  ultimo_evento_em timestamptz,
  ultima_mensagem_em timestamptz,
  ultimo_erro_em timestamptz,
  ultimo_erro text,
  criado_em timestamptz not null default now(),
  criado_por uuid references auth.users (id) on delete set null,
  unique (tipo, url_base, sessao)
);
comment on table public.canais is 'Canal de WhatsApp de uma empresa (sessão WAHA). A empresa da mensagem vem daqui (R-10).';
create index canais_empresa_idx on public.canais (empresa_id);
create index canais_criado_por_idx on public.canais (criado_por);

create table public.contatos (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  nome text,
  nome_whatsapp text,
  telefone text check (telefone ~ '^[0-9]{8,15}$'),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
comment on table public.contatos is 'Cliente final de uma empresa. Telefone só com dígitos (DDI+DDD+número).';
create unique index contatos_empresa_telefone_uq on public.contatos (empresa_id, telefone) where telefone is not null;
create index contatos_empresa_idx on public.contatos (empresa_id);

create trigger contatos_atualizado_em
before update on public.contatos
for each row execute function app.tocar_atualizado_em();

create table public.contato_identidades (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  contato_id uuid not null references public.contatos (id) on delete cascade,
  canal_id uuid not null references public.canais (id) on delete cascade,
  jid text not null check (jid ~ '^[0-9A-Za-z._-]+@(c\.us|lid)$'),
  criado_em timestamptz not null default now(),
  unique (canal_id, jid)
);
comment on table public.contato_identidades is 'Endereços do contato no canal: telefone (@c.us) e LID (@lid) do WhatsApp.';
create index contato_identidades_contato_idx on public.contato_identidades (contato_id);
create index contato_identidades_empresa_idx on public.contato_identidades (empresa_id);

create table public.conversas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  canal_id uuid not null references public.canais (id) on delete restrict,
  contato_id uuid not null references public.contatos (id) on delete restrict,
  ultima_mensagem_em timestamptz,
  ultima_previa text,
  ultima_origem text check (ultima_origem in ('cliente', 'celular', 'automacao')),
  total_mensagens integer not null default 0,
  criado_em timestamptz not null default now(),
  unique (canal_id, contato_id)
);
comment on table public.conversas is 'Linha do tempo de um contato num canal. Atendimentos (P2+) ficam dentro dela.';
create index conversas_empresa_recentes_idx on public.conversas (empresa_id, ultima_mensagem_em desc nulls last);
create index conversas_contato_idx on public.conversas (contato_id);

create table public.mensagens (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  canal_id uuid not null references public.canais (id) on delete restrict,
  conversa_id uuid not null references public.conversas (id) on delete restrict,
  id_externo text not null check (length(id_externo) between 1 and 200),
  direcao text not null check (direcao in ('entrada', 'saida')),
  origem text not null check (origem in ('cliente', 'celular', 'automacao')),
  tipo text not null check (tipo in ('texto', 'audio', 'imagem', 'video', 'documento', 'figurinha', 'localizacao', 'contato', 'outro')),
  texto text,
  midia_status text not null default 'nenhuma' check (midia_status in ('nenhuma', 'pendente', 'ok', 'falhou', 'ignorada')),
  midia_path text,
  midia_mime text,
  midia_nome text,
  midia_bytes bigint,
  midia_erro text,
  apagada_em timestamptz,
  enviada_em timestamptz not null,
  recebida_em timestamptz not null default now(),
  check ((direcao = 'entrada') = (origem = 'cliente')),
  unique (canal_id, id_externo)
);
comment on table public.mensagens is 'Mensagens do canal. Chave única (canal_id, id_externo): repetir o evento não duplica (R-11).';
comment on column public.mensagens.origem is 'cliente | celular (resposta pelo app no número da loja, R-14) | automacao (enviada pela API: bot/n8n)';
create index mensagens_conversa_idx on public.mensagens (conversa_id, enviada_em);
create index mensagens_empresa_idx on public.mensagens (empresa_id, enviada_em desc);

create table public.canal_eventos (
  id bigint generated always as identity primary key,
  canal_id uuid not null references public.canais (id) on delete cascade,
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  evento text not null,
  id_evento text,
  resultado text not null check (resultado in ('gravado', 'repetido', 'ignorado', 'erro')),
  detalhe text,
  recebido_em timestamptz not null default now()
);
comment on table public.canal_eventos is 'Registro técnico dos eventos recebidos (saúde do canal). Sem conteúdo de mensagem.';
create index canal_eventos_canal_idx on public.canal_eventos (canal_id, recebido_em desc);
create index canal_eventos_empresa_idx on public.canal_eventos (empresa_id);

-- ---------------------------------------------------------------------------
-- RLS e permissões (R-04, R-72)
-- ---------------------------------------------------------------------------
alter table public.canais enable row level security;
alter table public.contatos enable row level security;
alter table public.contato_identidades enable row level security;
alter table public.conversas enable row level security;
alter table public.mensagens enable row level security;
alter table public.canal_eventos enable row level security;

revoke all on public.canais, public.contatos, public.contato_identidades, public.conversas, public.mensagens, public.canal_eventos from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.canais, public.contatos, public.contato_identidades, public.conversas, public.mensagens, public.canal_eventos
  from authenticated;
grant select on public.canais, public.contatos, public.contato_identidades, public.conversas, public.mensagens, public.canal_eventos
  to authenticated;

-- Canais (metadados, sem segredo): admin/gestor da empresa e plataforma (saúde do canal).
create policy canais_ler on public.canais
for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or (select app.eh_plataforma())
);

-- Conteúdo de cliente: só admin/gestor da empresa. A plataforma NÃO lê (R-03).
create policy contatos_ler on public.contatos
for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))));

create policy contato_identidades_ler on public.contato_identidades
for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))));

create policy conversas_ler on public.conversas
for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))));

create policy mensagens_ler on public.mensagens
for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor']))));

-- Eventos técnicos: admin da empresa e plataforma.
create policy canal_eventos_ler on public.canal_eventos
for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin'])))
  or (select app.eh_plataforma())
);

-- ---------------------------------------------------------------------------
-- Funções da edge function (só service_role)
-- ---------------------------------------------------------------------------

-- Grava uma mensagem normalizada pela edge function. Idempotente pela chave (canal_id, id_externo).
-- p_msg: id_externo, direcao, origem, tipo, texto, enviada_em (epoch s), jids (text[]), telefone,
--        nome_whatsapp, tem_midia, midia_mime, midia_nome.
create or replace function public.canal_registrar_mensagem(p_canal uuid, p_msg jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_jids text[];
  v_telefone text := nullif(p_msg ->> 'telefone', '');
  v_nome text := nullif(btrim(coalesce(p_msg ->> 'nome_whatsapp', '')), '');
  v_contato uuid;
  v_conversa uuid;
  v_msg uuid;
  v_status text;
  v_enviada timestamptz;
  v_origem text := p_msg ->> 'origem';
  v_jid text;
begin
  select c.empresa_id into v_empresa from public.canais c where c.id = p_canal and c.ativo;
  if v_empresa is null then
    raise exception 'Canal inexistente ou desativado.' using errcode = '22023';
  end if;

  select coalesce(array_agg(distinct j), '{}') into v_jids
  from jsonb_array_elements_text(coalesce(p_msg -> 'jids', '[]'::jsonb)) j
  where j ~ '^[0-9A-Za-z._-]+@(c\.us|lid)$';
  if cardinality(v_jids) = 0 then
    raise exception 'Mensagem sem identificação do contato.' using errcode = '22023';
  end if;
  if v_telefone is not null and v_telefone !~ '^[0-9]{8,15}$' then
    v_telefone := null;
  end if;

  -- O mesmo evento costuma chegar duas vezes ao mesmo tempo (message e message.any).
  -- A trava por canal + contato evita contato e conversa em dobro.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_canal::text || '|' || v_jids[1], 0));

  select m.id, m.midia_status, m.conversa_id into v_msg, v_status, v_conversa
  from public.mensagens m
  where m.canal_id = p_canal and m.id_externo = p_msg ->> 'id_externo';
  if v_msg is not null then
    return jsonb_build_object('repetida', true, 'mensagem_id', v_msg, 'empresa_id', v_empresa,
                              'conversa_id', v_conversa, 'midia_status', v_status);
  end if;

  -- Contato: primeiro pelos endereços no canal, depois pelo telefone na empresa.
  select i.contato_id into v_contato
  from public.contato_identidades i
  where i.canal_id = p_canal and i.jid = any (v_jids)
  order by i.criado_em
  limit 1;
  if v_contato is null and v_telefone is not null then
    select c.id into v_contato from public.contatos c where c.empresa_id = v_empresa and c.telefone = v_telefone;
  end if;
  if v_contato is null then
    insert into public.contatos (empresa_id, telefone, nome_whatsapp)
    values (v_empresa, v_telefone, case when v_origem = 'cliente' then v_nome end)
    returning id into v_contato;
  else
    update public.contatos c
    set telefone = coalesce(c.telefone, v_telefone),
        nome_whatsapp = case when v_origem = 'cliente' and v_nome is not null then v_nome else c.nome_whatsapp end
    where c.id = v_contato
      and ((c.telefone is null and v_telefone is not null
            and not exists (select 1 from public.contatos o where o.empresa_id = v_empresa and o.telefone = v_telefone))
           or (v_origem = 'cliente' and v_nome is not null and c.nome_whatsapp is distinct from v_nome));
  end if;

  foreach v_jid in array v_jids loop
    insert into public.contato_identidades (empresa_id, contato_id, canal_id, jid)
    values (v_empresa, v_contato, p_canal, v_jid)
    on conflict (canal_id, jid) do nothing;
  end loop;

  insert into public.conversas (empresa_id, canal_id, contato_id)
  values (v_empresa, p_canal, v_contato)
  on conflict (canal_id, contato_id) do nothing;
  select cv.id into v_conversa from public.conversas cv where cv.canal_id = p_canal and cv.contato_id = v_contato;

  v_enviada := coalesce(pg_catalog.to_timestamp((p_msg ->> 'enviada_em')::double precision), now());
  v_status := case when coalesce((p_msg ->> 'tem_midia')::boolean, false) then 'pendente' else 'nenhuma' end;

  insert into public.mensagens (empresa_id, canal_id, conversa_id, id_externo, direcao, origem, tipo, texto,
                                midia_status, midia_mime, midia_nome, enviada_em)
  values (v_empresa, p_canal, v_conversa, p_msg ->> 'id_externo', p_msg ->> 'direcao', v_origem,
          coalesce(p_msg ->> 'tipo', 'texto'), nullif(p_msg ->> 'texto', ''), v_status,
          nullif(p_msg ->> 'midia_mime', ''), nullif(p_msg ->> 'midia_nome', ''), v_enviada)
  returning id into v_msg;

  update public.conversas cv
  set total_mensagens = cv.total_mensagens + 1,
      ultima_mensagem_em = greatest(cv.ultima_mensagem_em, v_enviada),
      ultima_previa = case when cv.ultima_mensagem_em is null or v_enviada >= cv.ultima_mensagem_em
                           then left(coalesce(nullif(p_msg ->> 'texto', ''), '[' || coalesce(p_msg ->> 'tipo', 'mensagem') || ']'), 140)
                           else cv.ultima_previa end,
      ultima_origem = case when cv.ultima_mensagem_em is null or v_enviada >= cv.ultima_mensagem_em
                           then v_origem else cv.ultima_origem end
  where cv.id = v_conversa;

  update public.canais c
  set ultima_mensagem_em = greatest(c.ultima_mensagem_em, v_enviada)
  where c.id = p_canal;

  return jsonb_build_object('repetida', false, 'mensagem_id', v_msg, 'empresa_id', v_empresa,
                            'conversa_id', v_conversa, 'midia_status', v_status);
end;
$$;

-- Resultado do download da mídia (feito pela edge function).
create or replace function public.canal_marcar_midia(
  p_mensagem uuid, p_status text, p_path text default null, p_bytes bigint default null, p_erro text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_status not in ('ok', 'falhou', 'ignorada') then
    raise exception 'Status de mídia inválido: %', p_status using errcode = '22023';
  end if;
  update public.mensagens m
  set midia_status = p_status,
      midia_path = coalesce(p_path, m.midia_path),
      midia_bytes = coalesce(p_bytes, m.midia_bytes),
      midia_erro = case when p_status = 'ok' then null else left(p_erro, 300) end
  where m.id = p_mensagem and m.midia_status <> 'ok';
end;
$$;

-- Mensagem apagada pelo remetente (message.revoked). Guarda a mensagem e marca a hora.
create or replace function public.canal_marcar_apagada(p_canal uuid, p_id_externo text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
begin
  update public.mensagens m
  set apagada_em = coalesce(m.apagada_em, now())
  where m.canal_id = p_canal
    and (m.id_externo = p_id_externo or m.id_externo like '%\_' || replace(replace(p_id_externo, '%', ''), '_', '\_'));
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Registro técnico de cada evento e atualização da saúde do canal.
create or replace function public.canal_registrar_evento(
  p_canal uuid, p_evento text, p_id_evento text, p_resultado text,
  p_detalhe text default null, p_status_sessao text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
begin
  select c.empresa_id into v_empresa from public.canais c where c.id = p_canal;
  if v_empresa is null then
    return;
  end if;
  insert into public.canal_eventos (canal_id, empresa_id, evento, id_evento, resultado, detalhe)
  values (p_canal, v_empresa, left(coalesce(p_evento, '?'), 60), left(p_id_evento, 80), p_resultado, left(p_detalhe, 300));

  update public.canais c
  set ultimo_evento_em = now(),
      status_sessao = coalesce(left(p_status_sessao, 40), c.status_sessao),
      ultimo_erro_em = case when p_resultado = 'erro' then now() else c.ultimo_erro_em end,
      ultimo_erro = case when p_resultado = 'erro' then left(p_detalhe, 300) else c.ultimo_erro end
  where c.id = p_canal;
end;
$$;

revoke all on function public.canal_registrar_mensagem(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.canal_marcar_midia(uuid, text, text, bigint, text) from public, anon, authenticated;
revoke all on function public.canal_marcar_apagada(uuid, text) from public, anon, authenticated;
revoke all on function public.canal_registrar_evento(uuid, text, text, text, text, text) from public, anon, authenticated;
grant execute on function public.canal_registrar_mensagem(uuid, jsonb) to service_role;
grant execute on function public.canal_marcar_midia(uuid, text, text, bigint, text) to service_role;
grant execute on function public.canal_marcar_apagada(uuid, text) to service_role;
grant execute on function public.canal_registrar_evento(uuid, text, text, text, text, text) to service_role;

-- ---------------------------------------------------------------------------
-- Funções do painel S7ven (nascem com REVOKE; GRANT depois do deploy, R-74)
-- ---------------------------------------------------------------------------
create or replace function public.plataforma_criar_canal_waha(
  p_empresa uuid, p_nome text, p_sessao text, p_url_base text, p_segredo_hmac_ref text, p_segredo_api_ref text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_url text := regexp_replace(btrim(coalesce(p_url_base, '')), '/+$', '');
begin
  if not app.eh_plataforma() then
    raise exception 'Apenas a equipe S7ven pode cadastrar canais.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.empresas e where e.id = p_empresa) then
    raise exception 'Empresa não encontrada.' using errcode = '22023';
  end if;
  if v_url !~ '^https://[^/\s]+$' then
    raise exception 'Informe o endereço da WAHA no formato https://servidor (sem caminho).' using errcode = '22023';
  end if;
  if upper(btrim(coalesce(p_segredo_hmac_ref, ''))) !~ '^[A-Z][A-Z0-9_]{2,60}$'
     or upper(btrim(coalesce(p_segredo_api_ref, ''))) !~ '^[A-Z][A-Z0-9_]{2,60}$' then
    raise exception 'Nome de secret inválido. Use letras maiúsculas, números e _ (ex.: WAHA_EP_HMAC).' using errcode = '22023';
  end if;

  insert into public.canais (empresa_id, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref, criado_por)
  values (p_empresa, btrim(p_nome), btrim(p_sessao), v_url,
          upper(btrim(p_segredo_hmac_ref)), upper(btrim(p_segredo_api_ref)), (select auth.uid()))
  returning id into v_id;

  perform app.registrar_auditoria(p_empresa, 'canal.criar', 'canal', v_id::text, null,
    jsonb_build_object('nome', btrim(p_nome), 'sessao', btrim(p_sessao), 'url_base', v_url,
                       'segredo_hmac_ref', upper(btrim(p_segredo_hmac_ref)), 'segredo_api_ref', upper(btrim(p_segredo_api_ref))));
  return v_id;
end;
$$;

create or replace function public.plataforma_definir_canal_ativo(p_canal uuid, p_ativo boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_empresa uuid;
  v_antes boolean;
begin
  if not app.eh_plataforma() then
    raise exception 'Apenas a equipe S7ven pode ativar ou desativar canais.' using errcode = '42501';
  end if;
  select c.empresa_id, c.ativo into v_empresa, v_antes from public.canais c where c.id = p_canal for update;
  if v_empresa is null then
    raise exception 'Canal não encontrado.' using errcode = '22023';
  end if;
  if v_antes = p_ativo then
    return;
  end if;
  update public.canais set ativo = p_ativo where id = p_canal;
  perform app.registrar_auditoria(v_empresa, case when p_ativo then 'canal.ativar' else 'canal.desativar' end,
    'canal', p_canal::text, jsonb_build_object('ativo', v_antes), jsonb_build_object('ativo', p_ativo));
end;
$$;

-- Saúde dos canais: contagens das últimas 24 h (sem conteúdo de mensagem). Plataforma ou admin.
create or replace function public.saude_canais(p_empresa uuid default null)
returns table (
  canal_id uuid, empresa_id uuid, nome text, sessao text, ativo boolean, status_sessao text,
  ultimo_evento_em timestamptz, ultima_mensagem_em timestamptz, ultimo_erro_em timestamptz, ultimo_erro text,
  eventos_24h bigint, erros_24h bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_plataforma boolean := app.eh_plataforma();
  v_empresas uuid[] := array(select app.empresas_com_papel(array['admin']));
begin
  if not v_plataforma and cardinality(v_empresas) = 0 then
    raise exception 'Sem permissão para ver a saúde dos canais.' using errcode = '42501';
  end if;
  return query
  select c.id, c.empresa_id, c.nome, c.sessao, c.ativo, c.status_sessao,
         c.ultimo_evento_em, c.ultima_mensagem_em, c.ultimo_erro_em, c.ultimo_erro,
         (select count(*) from public.canal_eventos ev where ev.canal_id = c.id and ev.recebido_em > now() - interval '24 hours'),
         (select count(*) from public.canal_eventos ev where ev.canal_id = c.id and ev.recebido_em > now() - interval '24 hours' and ev.resultado = 'erro')
  from public.canais c
  where (v_plataforma or c.empresa_id = any (v_empresas))
    and (p_empresa is null or c.empresa_id = p_empresa)
  order by c.criado_em;
end;
$$;

revoke all on function public.plataforma_criar_canal_waha(uuid, text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.plataforma_definir_canal_ativo(uuid, boolean) from public, anon, authenticated;
revoke all on function public.saude_canais(uuid) from public, anon, authenticated;
