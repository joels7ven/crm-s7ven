-- P3 · Resposta pela caixa: outbox de envio, status de entrega, bloqueio após transferência,
-- pausa da IA, resposta pelo celular, notas internas com @menção e tema visual.
-- Regras: R-13, R-14, R-24, R-25, R-31, R-34, R-51, R-60, R-61, R-70, R-72, R-73, R-74.
-- Entrega: o app grava em `envios` (banco valida responsável e versão) e chama a edge function
-- `enviar-mensagem`, que reivindica o envio (uma vez só), manda à WAHA e devolve o resultado.

-- ---------------------------------------------------------------------------
-- Colunas novas
-- ---------------------------------------------------------------------------
alter table public.empresas
  add column if not exists tema text not null default 'claro' check (tema in ('claro', 'grafite', 's7ven')),
  add column if not exists pausa_ia_celular_min integer not null default 120 check (pausa_ia_celular_min between 0 and 10080);
comment on column public.empresas.tema is 'Tema visual padrão da empresa: claro (A), grafite (B) ou s7ven (C).';
comment on column public.empresas.pausa_ia_celular_min is 'Depois de uma resposta pelo celular da loja, a IA fica pausada na conversa por este tempo (R-14).';

alter table public.perfis
  add column if not exists tema text check (tema in ('claro', 'grafite', 's7ven'));
comment on column public.perfis.tema is 'Tema escolhido pelo próprio usuário. Nulo: usa o da empresa.';

alter table public.conversas
  add column if not exists ultima_resposta_celular_em timestamptz;

-- Origem nova: mensagem enviada por um vendedor pela caixa.
do $$
declare
  r record;
begin
  for r in
    select c.conname, c.conrelid::regclass::text as tabela from pg_constraint c
    where c.contype = 'c'
      and c.conrelid in ('public.mensagens'::regclass, 'public.conversas'::regclass)
      and pg_get_constraintdef(c.oid) like '%''automacao''%'
      and pg_get_constraintdef(c.oid) not like '%direcao%'
  loop
    execute format('alter table %s drop constraint %I', r.tabela, r.conname);
  end loop;
end $$;
alter table public.mensagens add constraint mensagens_origem_check check (origem in ('cliente', 'celular', 'automacao', 'vendedor'));
alter table public.conversas add constraint conversas_ultima_origem_check check (ultima_origem in ('cliente', 'celular', 'automacao', 'vendedor'));
comment on column public.mensagens.origem is 'cliente | celular (app no número da loja, R-14) | automacao (API: bot/n8n) | vendedor (caixa do Chat Closer)';

alter table public.mensagens
  add column if not exists autor_membro_id uuid references public.membros (id) on delete set null,
  add column if not exists envio_id uuid;
create index if not exists mensagens_autor_idx on public.mensagens (autor_membro_id) where autor_membro_id is not null;

-- ---------------------------------------------------------------------------
-- Outbox
-- ---------------------------------------------------------------------------
create table public.envios (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  canal_id uuid not null references public.canais (id) on delete restrict,
  conversa_id uuid not null references public.conversas (id) on delete restrict,
  atendimento_id uuid not null references public.atendimentos (id) on delete restrict,
  versao_atendimento integer not null,
  autor_membro_id uuid not null references public.membros (id) on delete restrict,
  chave uuid not null unique,
  texto text not null check (length(btrim(texto)) between 1 and 4096),
  status text not null default 'pendente' check (status in ('pendente', 'enviando', 'enviado', 'falhou', 'bloqueado')),
  tentativas integer not null default 0,
  erro text,
  id_externo text,
  reivindicado_em timestamptz,
  enviado_em timestamptz,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
comment on table public.envios is 'Fila de saída da caixa. Chave do app = idempotência; reivindicação atômica = nunca envia em dobro.';
comment on column public.envios.status is 'pendente → enviando → enviado | falhou (pode reenviar) | bloqueado (atendimento mudou de dono ou de versão, R-24)';
create index envios_conversa_idx on public.envios (conversa_id, criado_em);
create index envios_atendimento_idx on public.envios (atendimento_id);
create index envios_autor_idx on public.envios (autor_membro_id);
create index envios_canal_idx on public.envios (canal_id);
create index envios_empresa_idx on public.envios (empresa_id, criado_em desc);
create index envios_id_externo_idx on public.envios (canal_id, id_externo) where id_externo is not null;

create trigger envios_atualizado_em
before update on public.envios
for each row execute function app.tocar_atualizado_em();

alter table public.mensagens
  add constraint mensagens_envio_fk foreign key (envio_id) references public.envios (id) on delete set null;
create index if not exists mensagens_envio_idx on public.mensagens (envio_id) where envio_id is not null;

-- ---------------------------------------------------------------------------
-- Notas internas (R-13): nunca vão ao cliente, tabela separada.
-- ---------------------------------------------------------------------------
create table public.notas_internas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete restrict,
  conversa_id uuid not null references public.conversas (id) on delete restrict,
  autor_membro_id uuid not null references public.membros (id) on delete restrict,
  texto text not null check (length(btrim(texto)) between 1 and 2000),
  mencoes uuid[] not null default '{}',
  criado_em timestamptz not null default now()
);
comment on table public.notas_internas is 'Nota da equipe dentro da conversa, com @menção. Nunca é enviada ao cliente (R-13).';
create index notas_internas_conversa_idx on public.notas_internas (conversa_id, criado_em);
create index notas_internas_autor_idx on public.notas_internas (autor_membro_id);
create index notas_internas_empresa_idx on public.notas_internas (empresa_id);

-- Alertas: @menção vai para a pessoa mencionada.
do $$
declare
  r record;
begin
  for r in select c.conname from pg_constraint c
           where c.conrelid = 'public.alertas'::regclass and c.contype = 'c' and pg_get_constraintdef(c.oid) like '%atraso_primeira_resposta%'
  loop
    execute format('alter table public.alertas drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.alertas add constraint alertas_tipo_check check (tipo in ('atraso_primeira_resposta', 'mencao'));
alter table public.alertas add column if not exists nota_id uuid references public.notas_internas (id) on delete cascade;
create index if not exists alertas_nota_idx on public.alertas (nota_id) where nota_id is not null;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.envios enable row level security;
alter table public.notas_internas enable row level security;
revoke all on public.envios, public.notas_internas from anon, authenticated;
grant select on public.envios, public.notas_internas to authenticated;

create policy envios_ler on public.envios for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or conversa_id = any (array(select app.conversas_do_vendedor()))
);

create policy notas_internas_ler on public.notas_internas for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or conversa_id = any (array(select app.conversas_do_vendedor()))
);

drop policy if exists alertas_ler on public.alertas;
create policy alertas_ler on public.alertas for select to authenticated
using (
  empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor'])))
  or (tipo = 'mencao' and membro_id = any (array(select app.meus_membros())))
);

-- ---------------------------------------------------------------------------
-- Vínculo da mensagem do webhook com o envio (o webhook pode chegar antes ou depois da confirmação)
-- ---------------------------------------------------------------------------
create or replace function app.mensagem_vincular_envio()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_envio public.envios;
begin
  if new.direcao <> 'saida' or new.origem = 'celular' then
    return new;
  end if;
  select * into v_envio from public.envios e
  where e.canal_id = new.canal_id and e.id_externo = new.id_externo
  limit 1;
  if v_envio.id is null then
    -- A WAHA nem sempre devolve o id no envio: casa pelo texto na mesma conversa, nos últimos 10 min.
    -- Inclui 'falhou': se a WAHA demorou mas entregou, o webhook corrige o status e o reenvio não duplica.
    select * into v_envio from public.envios e
    where e.conversa_id = new.conversa_id and e.id_externo is null and e.status in ('enviando', 'enviado', 'falhou')
      and e.texto = new.texto and e.criado_em >= now() - interval '10 minutes'
    order by e.criado_em
    limit 1;
    if v_envio.id is not null then
      update public.envios set id_externo = new.id_externo,
        status = 'enviado', enviado_em = coalesce(enviado_em, new.enviada_em), erro = null
      where id = v_envio.id;
    end if;
  end if;
  if v_envio.id is not null then
    new.origem := 'vendedor';
    new.autor_membro_id := v_envio.autor_membro_id;
    new.envio_id := v_envio.id;
  end if;
  return new;
end;
$$;
revoke all on function app.mensagem_vincular_envio() from public, anon, authenticated;

create trigger mensagens_vincular_envio
before insert on public.mensagens
for each row execute function app.mensagem_vincular_envio();

-- Resposta pelo celular (R-14): conta como resposta humana e pausa a IA.
create or replace function app.mensagem_resposta_celular()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_atendimento uuid;
begin
  if new.origem <> 'celular' then
    return null;
  end if;
  update public.conversas set ultima_resposta_celular_em = greatest(ultima_resposta_celular_em, new.enviada_em)
  where id = new.conversa_id;
  select a.id into v_atendimento from public.atendimentos a
  where a.conversa_id = new.conversa_id and a.status in ('em_atendimento', 'aguardando_cliente');
  if v_atendimento is not null then
    perform app.registrar_resposta_humana(v_atendimento, new.enviada_em);
  end if;
  return null;
end;
$$;
revoke all on function app.mensagem_resposta_celular() from public, anon, authenticated;

create trigger mensagens_resposta_celular
after insert on public.mensagens
for each row execute function app.mensagem_resposta_celular();

-- ---------------------------------------------------------------------------
-- Envio pela caixa (usuário) — REVOKE até o deploy (R-74)
-- ---------------------------------------------------------------------------

-- O responsável manda a mensagem com a versão que está vendo (R-24). A chave vem do app: repetir não duplica.
create or replace function public.enviar_mensagem(p_atendimento uuid, p_versao integer, p_texto text, p_chave uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a public.atendimentos;
  v_conversa public.conversas;
  v_eu uuid;
  v_envio public.envios;
begin
  if p_chave is null then
    raise exception 'Envio sem chave.' using errcode = '22023';
  end if;
  select * into v_envio from public.envios where chave = p_chave;
  if v_envio.id is not null then
    if v_envio.autor_membro_id <> all (array(select app.meus_membros())) then
      raise exception 'Envio de outra pessoa.' using errcode = '42501';
    end if;
    return jsonb_build_object('envio_id', v_envio.id, 'status', v_envio.status, 'repetido', true);
  end if;
  if p_texto is null or length(btrim(p_texto)) = 0 then
    raise exception 'Escreva a mensagem.' using errcode = '22023';
  end if;
  if length(p_texto) > 4096 then
    raise exception 'Mensagem longa demais (máximo 4.096 caracteres).' using errcode = '22023';
  end if;

  select * into v_a from public.atendimentos where id = p_atendimento for update;
  if v_a.id is null then
    raise exception 'Atendimento não encontrado.' using errcode = '22023';
  end if;
  select m.id into v_eu from public.membros m
  where m.id = v_a.responsavel_id and m.usuario_id = (select auth.uid()) and m.ativo;
  if v_eu is null or v_a.status not in ('em_atendimento', 'aguardando_cliente') then
    raise exception 'Este atendimento não está com você. O envio foi bloqueado.' using errcode = '42501';
  end if;
  if v_a.versao <> p_versao then
    raise exception 'Este atendimento mudou enquanto você escrevia. Atualize a tela; seu texto foi mantido.' using errcode = '40001';
  end if;

  select * into v_conversa from public.conversas where id = v_a.conversa_id;
  insert into public.envios (empresa_id, canal_id, conversa_id, atendimento_id, versao_atendimento, autor_membro_id, chave, texto)
  values (v_a.empresa_id, v_conversa.canal_id, v_a.conversa_id, v_a.id, v_a.versao, v_eu, p_chave, p_texto)
  returning * into v_envio;
  return jsonb_build_object('envio_id', v_envio.id, 'status', v_envio.status, 'repetido', false);
end;
$$;

-- Reenviar depois de falha: só o autor, e só se ainda for o responsável na mesma versão.
create or replace function public.reenviar_mensagem(p_envio uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_envio public.envios;
begin
  select * into v_envio from public.envios where id = p_envio for update;
  if v_envio.id is null or v_envio.autor_membro_id <> all (array(select app.meus_membros())) then
    raise exception 'Envio não encontrado.' using errcode = '42501';
  end if;
  if v_envio.status <> 'falhou' then
    return jsonb_build_object('envio_id', v_envio.id, 'status', v_envio.status);
  end if;
  -- Falha por demora pode ter sido entregue: se a mensagem já apareceu na conversa, não reenvia.
  if exists (select 1 from public.mensagens m
             where m.conversa_id = v_envio.conversa_id and m.direcao = 'saida' and m.texto = v_envio.texto
               and m.recebida_em >= v_envio.criado_em) then
    update public.envios set status = 'enviado', erro = null, enviado_em = coalesce(enviado_em, now()) where id = p_envio;
    return jsonb_build_object('envio_id', v_envio.id, 'status', 'enviado');
  end if;
  update public.envios set status = 'pendente', erro = null where id = p_envio;
  return jsonb_build_object('envio_id', v_envio.id, 'status', 'pendente');
end;
$$;

-- ---------------------------------------------------------------------------
-- Entrega (edge function enviar-mensagem, chave secreta)
-- ---------------------------------------------------------------------------

-- Reivindica o envio para entregar. Só passa uma vez por tentativa (pendente → enviando).
-- Confere de novo responsável e versão: quem perdeu o atendimento fica bloqueado (R-24).
create or replace function public.canal_reivindicar_envio(p_envio uuid, p_usuario uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_envio public.envios;
  v_a public.atendimentos;
  v_canal public.canais;
  v_chat text;
begin
  select * into v_envio from public.envios where id = p_envio for update;
  if v_envio.id is null then
    return jsonb_build_object('ok', false, 'motivo', 'nao_encontrado');
  end if;
  if not exists (select 1 from public.membros m where m.id = v_envio.autor_membro_id and m.usuario_id = p_usuario) then
    return jsonb_build_object('ok', false, 'motivo', 'outro_autor');
  end if;
  if v_envio.status <> 'pendente' then
    return jsonb_build_object('ok', false, 'motivo', 'status_' || v_envio.status);
  end if;

  select * into v_a from public.atendimentos where id = v_envio.atendimento_id;
  if v_a.responsavel_id is distinct from v_envio.autor_membro_id or v_a.versao <> v_envio.versao_atendimento
     or v_a.status not in ('em_atendimento', 'aguardando_cliente') then
    update public.envios set status = 'bloqueado', erro = 'O atendimento mudou de responsável antes do envio.' where id = p_envio;
    return jsonb_build_object('ok', false, 'motivo', 'bloqueado');
  end if;

  select * into v_canal from public.canais where id = v_envio.canal_id;
  if not v_canal.ativo then
    update public.envios set status = 'falhou', erro = 'Canal desativado.' where id = p_envio;
    return jsonb_build_object('ok', false, 'motivo', 'canal_desativado');
  end if;

  -- Destino: telefone (@c.us) quando houver; senão o LID.
  select i.jid into v_chat from public.contato_identidades i
  join public.conversas c on c.contato_id = i.contato_id and c.id = v_envio.conversa_id
  where i.canal_id = v_envio.canal_id
  order by (i.jid like '%@c.us') desc, i.criado_em
  limit 1;
  if v_chat is null then
    update public.envios set status = 'falhou', erro = 'Contato sem endereço de WhatsApp.' where id = p_envio;
    return jsonb_build_object('ok', false, 'motivo', 'sem_destino');
  end if;

  update public.envios set status = 'enviando', tentativas = tentativas + 1, reivindicado_em = now(), erro = null
  where id = p_envio;
  return jsonb_build_object('ok', true, 'tipo', v_canal.tipo, 'texto', v_envio.texto, 'chat_id', v_chat, 'sessao', v_canal.sessao,
                            'url_base', v_canal.url_base, 'segredo_api_ref', v_canal.segredo_api_ref);
end;
$$;

-- Resultado da entrega. Sucesso grava a mensagem na conversa (ou vincula a que o webhook já gravou).
create or replace function public.canal_concluir_envio(p_envio uuid, p_ok boolean, p_id_externo text default null, p_erro text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_envio public.envios;
  v_nova boolean;
begin
  select * into v_envio from public.envios where id = p_envio for update;
  if v_envio.id is null then
    return jsonb_build_object('ok', false);
  end if;
  if v_envio.status = 'enviado' then
    -- O webhook pode ter confirmado antes (vínculo pelo texto): ainda conta como resposta humana.
    perform app.registrar_resposta_humana(v_envio.atendimento_id, coalesce(v_envio.enviado_em, now()));
    return jsonb_build_object('ok', true, 'repetido', true);
  end if;

  if not p_ok then
    update public.envios set status = 'falhou', erro = left(coalesce(p_erro, 'Falha no envio.'), 500) where id = p_envio;
    return jsonb_build_object('ok', true, 'status', 'falhou');
  end if;

  update public.envios
  set status = 'enviado', enviado_em = now(), erro = null, id_externo = coalesce(nullif(p_id_externo, ''), id_externo)
  where id = p_envio
  returning * into v_envio;

  perform app.registrar_resposta_humana(v_envio.atendimento_id, now());

  if v_envio.id_externo is not null then
    insert into public.mensagens (empresa_id, canal_id, conversa_id, id_externo, direcao, origem, tipo, texto, enviada_em,
                                  autor_membro_id, envio_id)
    values (v_envio.empresa_id, v_envio.canal_id, v_envio.conversa_id, v_envio.id_externo, 'saida', 'vendedor', 'texto',
            v_envio.texto, now(), v_envio.autor_membro_id, v_envio.id)
    on conflict (canal_id, id_externo) do update
      set origem = 'vendedor', autor_membro_id = excluded.autor_membro_id, envio_id = excluded.envio_id
    returning (xmax = 0) into v_nova;
    update public.conversas
    set total_mensagens = total_mensagens + case when v_nova then 1 else 0 end,
        ultima_mensagem_em = greatest(ultima_mensagem_em, now()),
        ultima_previa = left(v_envio.texto, 140),
        ultima_origem = 'vendedor'
    where id = v_envio.conversa_id;
  end if;
  return jsonb_build_object('ok', true, 'status', 'enviado');
end;
$$;

-- Para a IA (P4): pode responder nesta conversa? Pausa com atendimento humano ativo (R-51)
-- ou logo depois de resposta pelo celular da loja (R-14).
create or replace function public.ia_pode_responder(p_conversa uuid, p_momento timestamptz default now())
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when exists (select 1 from public.atendimentos a
                 where a.conversa_id = c.id and a.status in ('em_atendimento', 'aguardando_cliente'))
      then jsonb_build_object('pode', false, 'motivo', 'atendimento_humano')
    when c.ultima_resposta_celular_em is not null
         and c.ultima_resposta_celular_em > p_momento - make_interval(mins => e.pausa_ia_celular_min)
      then jsonb_build_object('pode', false, 'motivo', 'resposta_pelo_celular',
                              'ate', c.ultima_resposta_celular_em + make_interval(mins => e.pausa_ia_celular_min))
    else jsonb_build_object('pode', true)
  end
  from public.conversas c join public.empresas e on e.id = c.empresa_id
  where c.id = p_conversa;
$$;

revoke all on function public.enviar_mensagem(uuid, integer, text, uuid) from public, anon, authenticated;
revoke all on function public.reenviar_mensagem(uuid) from public, anon, authenticated;
revoke all on function public.canal_reivindicar_envio(uuid, uuid) from public, anon, authenticated;
revoke all on function public.canal_concluir_envio(uuid, boolean, text, text) from public, anon, authenticated;
revoke all on function public.ia_pode_responder(uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.canal_reivindicar_envio(uuid, uuid) to service_role;
grant execute on function public.canal_concluir_envio(uuid, boolean, text, text) to service_role;
grant execute on function public.ia_pode_responder(uuid, timestamptz) to service_role;

-- ---------------------------------------------------------------------------
-- Notas internas e tema
-- ---------------------------------------------------------------------------
create or replace function public.criar_nota(p_conversa uuid, p_texto text, p_mencoes uuid[] default '{}')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_conversa public.conversas;
  v_autor uuid;
  v_id uuid;
  v_mencoes uuid[];
begin
  select * into v_conversa from public.conversas where id = p_conversa;
  if v_conversa.id is null
     or not (app.tem_papel(v_conversa.empresa_id, array['admin', 'gestor'])
             or p_conversa = any (array(select app.conversas_do_vendedor()))) then
    raise exception 'Conversa não encontrada.' using errcode = '42501';
  end if;
  if p_texto is null or length(btrim(p_texto)) = 0 then
    raise exception 'Escreva a nota.' using errcode = '22023';
  end if;
  select m.id into v_autor from public.membros m
  where m.empresa_id = v_conversa.empresa_id and m.usuario_id = (select auth.uid()) and m.ativo;

  select coalesce(array_agg(distinct m.id), '{}') into v_mencoes
  from public.membros m
  where m.id = any (coalesce(p_mencoes, '{}')) and m.empresa_id = v_conversa.empresa_id and m.ativo and m.id <> v_autor;

  insert into public.notas_internas (empresa_id, conversa_id, autor_membro_id, texto, mencoes)
  values (v_conversa.empresa_id, p_conversa, v_autor, btrim(p_texto), v_mencoes)
  returning id into v_id;

  insert into public.alertas (empresa_id, tipo, chave, atendimento_id, membro_id, nota_id, detalhes)
  select v_conversa.empresa_id, 'mencao', 'mencao:' || v_id || ':' || m, null, m, v_id,
         jsonb_build_object('conversa_id', p_conversa, 'autor_membro_id', v_autor, 'previa', left(btrim(p_texto), 140))
  from unnest(v_mencoes) m
  on conflict (chave) do nothing;
  return v_id;
end;
$$;

create or replace function public.definir_tema_empresa(p_empresa uuid, p_tema text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_antes text;
begin
  perform app.exigir_admin(p_empresa);
  if p_tema not in ('claro', 'grafite', 's7ven') then
    raise exception 'Tema inválido.' using errcode = '22023';
  end if;
  select tema into v_antes from public.empresas where id = p_empresa;
  update public.empresas set tema = p_tema where id = p_empresa;
  perform app.registrar_auditoria(p_empresa, 'empresa.tema', 'empresa', p_empresa::text,
    jsonb_build_object('tema', v_antes), jsonb_build_object('tema', p_tema));
end;
$$;

-- Tema pessoal (nulo = seguir o da empresa).
create or replace function public.definir_meu_tema(p_tema text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_tema is not null and p_tema not in ('claro', 'grafite', 's7ven') then
    raise exception 'Tema inválido.' using errcode = '22023';
  end if;
  update public.perfis set tema = p_tema where id = (select auth.uid());
end;
$$;

revoke all on function public.criar_nota(uuid, text, uuid[]) from public, anon, authenticated;
revoke all on function public.definir_tema_empresa(uuid, text) from public, anon, authenticated;
revoke all on function public.definir_meu_tema(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Realtime
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'envios') then
      execute 'alter publication supabase_realtime add table public.envios';
    end if;
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notas_internas') then
      execute 'alter publication supabase_realtime add table public.notas_internas';
    end if;
  end if;
end $$;
