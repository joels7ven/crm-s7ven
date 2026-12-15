-- P3 · Caixa final (design aprovado pelo Joel em 15/12/2026)
-- 1) Assinatura: o cliente vê "*Nome:*" no topo da mensagem do vendedor (empresa pode desligar).
-- 2) Nome que o cliente vê por vínculo (membros.nome_exibicao) e nome da IA na Caixa (empresas.nome_atendimento_ia).
-- 3) Aguardando cliente: o vendedor marca; volta sozinho para "em atendimento" quando o cliente escreve.
-- 4) Respostas rápidas por empresa (/atalho).
-- 5) Editar o nome do contato.

alter table public.empresas
  add column if not exists assinar_mensagens boolean not null default true,
  add column if not exists nome_atendimento_ia text check (nome_atendimento_ia is null or length(btrim(nome_atendimento_ia)) between 2 and 40);
comment on column public.empresas.assinar_mensagens is 'Mensagem do vendedor sai com "*Nome:*" no topo.';
comment on column public.empresas.nome_atendimento_ia is 'Como a IA aparece na Caixa (ex.: Atendimento EP).';

alter table public.membros
  add column if not exists nome_exibicao text check (nome_exibicao is null or length(btrim(nome_exibicao)) between 2 and 60);
comment on column public.membros.nome_exibicao is 'Nome que o cliente vê nesta empresa. Vazio = nome do perfil.';

alter table public.envios add column if not exists assinatura text;
comment on column public.envios.assinatura is 'Prefixo enviado antes do texto (ex.: "*Jozélio Ciríaco:*" + quebra de linha). Guardado no envio: trocar o nome depois não muda o que já saiu.';

-- Assinatura do membro, ou null se a empresa desligou ou não há nome.
create or replace function app.assinatura_do_membro(p_membro uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case when e.assinar_mensagens and n.nome is not null then '*' || n.nome || ':*' || chr(10) end
  from public.membros m
  join public.empresas e on e.id = m.empresa_id
  left join public.perfis p on p.id = m.usuario_id
  cross join lateral (select nullif(btrim(replace(coalesce(nullif(btrim(m.nome_exibicao), ''), p.nome, ''), '*', '')), '') as nome) n
  where m.id = p_membro;
$$;
revoke all on function app.assinatura_do_membro(uuid) from public, anon, authenticated;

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
  insert into public.envios (empresa_id, canal_id, conversa_id, atendimento_id, versao_atendimento, autor_membro_id, chave, texto, assinatura)
  values (v_a.empresa_id, v_conversa.canal_id, v_a.conversa_id, v_a.id, v_a.versao, v_eu, p_chave, p_texto, app.assinatura_do_membro(v_eu))
  returning * into v_envio;
  return jsonb_build_object('envio_id', v_envio.id, 'status', v_envio.status, 'repetido', false);
end;
$$;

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
             where m.conversa_id = v_envio.conversa_id and m.direcao = 'saida' and m.texto in (v_envio.texto, coalesce(v_envio.assinatura, '') || v_envio.texto)
               and m.recebida_em >= v_envio.criado_em) then
    update public.envios set status = 'enviado', erro = null, enviado_em = coalesce(enviado_em, now()) where id = p_envio;
    return jsonb_build_object('envio_id', v_envio.id, 'status', 'enviado');
  end if;
  update public.envios set status = 'pendente', erro = null where id = p_envio;
  return jsonb_build_object('envio_id', v_envio.id, 'status', 'pendente');
end;
$$;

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
  return jsonb_build_object('ok', true, 'tentativa', v_envio.tentativas + 1, 'tipo', v_canal.tipo, 'texto', coalesce(v_envio.assinatura, '') || v_envio.texto, 'chat_id', v_chat, 'sessao', v_canal.sessao,
                            'url_base', v_canal.url_base, 'segredo_api_ref', v_canal.segredo_api_ref);
end;
$$;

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
      and new.texto in (e.texto, coalesce(e.assinatura, '') || e.texto) and e.criado_em >= now() - interval '10 minutes'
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
    -- Guarda o texto sem a assinatura: a Caixa mostra o nome do autor no balão.
    if v_envio.assinatura is not null and new.texto = v_envio.assinatura || v_envio.texto then
      new.texto := v_envio.texto;
    end if;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Aguardando cliente (R-21: não ocupa vaga)
-- ---------------------------------------------------------------------------
create or replace function public.definir_aguardando(p_atendimento uuid, p_versao integer, p_aguardando boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a public.atendimentos;
begin
  select * into v_a from public.atendimentos where id = p_atendimento for update;
  if v_a.id is null then
    raise exception 'Atendimento não encontrado.' using errcode = '42501';
  end if;
  if not (app.tem_papel(v_a.empresa_id, array['admin', 'gestor'])
          or exists (select 1 from public.membros m where m.id = v_a.responsavel_id and m.usuario_id = (select auth.uid()) and m.ativo)) then
    raise exception 'Este atendimento não está com você.' using errcode = '42501';
  end if;
  if v_a.versao <> p_versao then
    raise exception 'Este atendimento mudou. Atualize a tela.' using errcode = '40001';
  end if;
  if v_a.status not in ('em_atendimento', 'aguardando_cliente') then
    raise exception 'Só um atendimento em andamento pode aguardar o cliente.' using errcode = '22023';
  end if;
  update public.atendimentos
  set status = case when p_aguardando then 'aguardando_cliente' else 'em_atendimento' end
  where id = p_atendimento
  returning * into v_a;
  perform app.registrar_auditoria(v_a.empresa_id, case when p_aguardando then 'atendimento.aguardando' else 'atendimento.retomado' end,
    'atendimento', v_a.id::text, null, null);
  return jsonb_build_object('status', v_a.status, 'versao', v_a.versao);
end;
$$;
revoke all on function public.definir_aguardando(uuid, integer, boolean) from public, anon, authenticated;

-- Cliente escreveu: a conversa que aguardava volta para o vendedor (e volta a ocupar vaga).
create or replace function app.mensagem_cliente_retoma()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.direcao = 'entrada' and new.origem = 'cliente' then
    update public.atendimentos set status = 'em_atendimento'
    where conversa_id = new.conversa_id and status = 'aguardando_cliente';
  end if;
  return null;
end;
$$;
revoke all on function app.mensagem_cliente_retoma() from public, anon, authenticated;
drop trigger if exists mensagens_cliente_retoma on public.mensagens;
create trigger mensagens_cliente_retoma
after insert on public.mensagens
for each row execute function app.mensagem_cliente_retoma();

-- ---------------------------------------------------------------------------
-- Respostas rápidas
-- ---------------------------------------------------------------------------
create table if not exists public.respostas_rapidas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas (id) on delete cascade,
  atalho text not null check (atalho ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(atalho) between 2 and 30),
  texto text not null check (length(btrim(texto)) between 1 and 1000),
  criado_por uuid references auth.users (id) on delete set null,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now(),
  unique (empresa_id, atalho)
);
comment on table public.respostas_rapidas is 'Textos prontos da empresa, chamados por /atalho na Caixa. {{nome}} vira o primeiro nome do cliente.';
alter table public.respostas_rapidas enable row level security;
revoke all on public.respostas_rapidas from anon, authenticated;
grant select on public.respostas_rapidas to authenticated;
drop policy if exists respostas_rapidas_ler on public.respostas_rapidas;
create policy respostas_rapidas_ler on public.respostas_rapidas for select to authenticated
using (empresa_id = any (array(select app.empresas_com_papel(array['admin', 'gestor', 'vendedor']))));

create or replace function public.salvar_resposta_rapida(p_empresa uuid, p_id uuid, p_atalho text, p_texto text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_atalho text := lower(btrim(coalesce(p_atalho, ''), ' /'));
begin
  if not app.tem_papel(p_empresa, array['admin', 'gestor']) then
    raise exception 'Só a gestão cadastra respostas rápidas.' using errcode = '42501';
  end if;
  if v_atalho !~ '^[a-z0-9]+(-[a-z0-9]+)*$' or length(v_atalho) not between 2 and 30 then
    raise exception 'Atalho: de 2 a 30 letras minúsculas, números ou hífen (ex.: entrega-hoje).' using errcode = '22023';
  end if;
  if p_texto is null or length(btrim(p_texto)) not between 1 and 1000 then
    raise exception 'Escreva o texto (até 1.000 caracteres).' using errcode = '22023';
  end if;
  if exists (select 1 from public.respostas_rapidas where empresa_id = p_empresa and atalho = v_atalho and id is distinct from p_id) then
    raise exception 'Já existe uma resposta com esse atalho.' using errcode = '23505';
  end if;
  if p_id is null then
    insert into public.respostas_rapidas (empresa_id, atalho, texto, criado_por)
    values (p_empresa, v_atalho, btrim(p_texto), (select auth.uid())) returning id into v_id;
  else
    update public.respostas_rapidas set atalho = v_atalho, texto = btrim(p_texto), atualizado_em = now()
    where id = p_id and empresa_id = p_empresa returning id into v_id;
    if v_id is null then
      raise exception 'Resposta não encontrada.' using errcode = '22023';
    end if;
  end if;
  perform app.registrar_auditoria(p_empresa, 'resposta_rapida.salvar', 'resposta_rapida', v_id::text, null, jsonb_build_object('atalho', v_atalho));
  return v_id;
end;
$$;

create or replace function public.remover_resposta_rapida(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_r public.respostas_rapidas;
begin
  select * into v_r from public.respostas_rapidas where id = p_id;
  if v_r.id is null or not app.tem_papel(v_r.empresa_id, array['admin', 'gestor']) then
    raise exception 'Resposta não encontrada.' using errcode = '42501';
  end if;
  delete from public.respostas_rapidas where id = p_id;
  perform app.registrar_auditoria(v_r.empresa_id, 'resposta_rapida.remover', 'resposta_rapida', p_id::text, to_jsonb(v_r) - 'empresa_id', null);
end;
$$;
revoke all on function public.salvar_resposta_rapida(uuid, uuid, text, text), public.remover_resposta_rapida(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Nomes: atendimento da empresa, nome que o cliente vê, nome do contato
-- ---------------------------------------------------------------------------
create or replace function public.configurar_assinatura(p_empresa uuid, p_assinar boolean, p_nome_ia text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_nome text := nullif(btrim(coalesce(p_nome_ia, '')), '');
begin
  perform app.exigir_admin(p_empresa);
  if v_nome is not null and length(v_nome) not between 2 and 40 then
    raise exception 'Nome da IA: de 2 a 40 caracteres.' using errcode = '22023';
  end if;
  update public.empresas set assinar_mensagens = coalesce(p_assinar, true), nome_atendimento_ia = v_nome where id = p_empresa;
  perform app.registrar_auditoria(p_empresa, 'empresa.assinatura', 'empresa', p_empresa::text, null,
    jsonb_build_object('assinar', coalesce(p_assinar, true), 'nome_ia', v_nome));
end;
$$;

-- O próprio usuário ou o admin da empresa.
create or replace function public.definir_nome_exibicao(p_membro uuid, p_nome text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_m public.membros;
  v_nome text := nullif(btrim(replace(coalesce(p_nome, ''), '*', '')), '');
begin
  select * into v_m from public.membros where id = p_membro;
  if v_m.id is null or not (v_m.usuario_id = (select auth.uid()) or app.tem_papel(v_m.empresa_id, array['admin']) or app.eh_plataforma()) then
    raise exception 'Vínculo não encontrado.' using errcode = '42501';
  end if;
  if v_nome is not null and length(v_nome) not between 2 and 60 then
    raise exception 'Nome: de 2 a 60 caracteres.' using errcode = '22023';
  end if;
  update public.membros set nome_exibicao = v_nome where id = p_membro;
  perform app.registrar_auditoria(v_m.empresa_id, 'membro.nome_exibicao', 'membro', p_membro::text,
    jsonb_build_object('nome', v_m.nome_exibicao), jsonb_build_object('nome', v_nome));
end;
$$;

-- Quem enxerga o contato (gestão ou vendedor com a conversa) pode corrigir o nome.
create or replace function public.editar_contato(p_contato uuid, p_nome text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_c public.contatos;
  v_nome text := nullif(btrim(coalesce(p_nome, '')), '');
begin
  select * into v_c from public.contatos where id = p_contato;
  if v_c.id is null or not (app.tem_papel(v_c.empresa_id, array['admin', 'gestor'])
                            or p_contato = any (array(select app.contatos_do_vendedor()))) then
    raise exception 'Contato não encontrado.' using errcode = '42501';
  end if;
  if v_nome is not null and length(v_nome) > 120 then
    raise exception 'Nome longo demais.' using errcode = '22023';
  end if;
  update public.contatos set nome = v_nome where id = p_contato;
  perform app.registrar_auditoria(v_c.empresa_id, 'contato.editar', 'contato', p_contato::text,
    jsonb_build_object('nome', v_c.nome), jsonb_build_object('nome', v_nome));
end;
$$;
revoke all on function public.configurar_assinatura(uuid, boolean, text), public.definir_nome_exibicao(uuid, text),
  public.editar_contato(uuid, text) from public, anon, authenticated;
