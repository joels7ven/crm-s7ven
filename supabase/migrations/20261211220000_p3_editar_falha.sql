-- P3 · Ajustes do ensaio (11/12/2026):
-- 1) Mensagem que falhou pode ser descartada e voltar para a caixa de texto para edição ("Editar").
-- 2) A entrega informa o número da tentativa (o canal simulado falha só na primeira, para treinar o reenvio).

do $$
declare
  r record;
begin
  for r in select c.conname from pg_constraint c
           where c.conrelid = 'public.envios'::regclass and c.contype = 'c' and pg_get_constraintdef(c.oid) like '%''bloqueado''%'
  loop
    execute format('alter table public.envios drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.envios add constraint envios_status_check
  check (status in ('pendente', 'enviando', 'enviado', 'falhou', 'bloqueado', 'descartado'));
comment on column public.envios.status is 'pendente → enviando → enviado | falhou (reenviar ou editar) | bloqueado (atendimento mudou de dono, R-24) | descartado (autor levou o texto de volta para editar)';

-- Descarta um envio que falhou ou foi bloqueado; o app devolve o texto à caixa de edição. Nunca toca no que foi enviado.
create or replace function public.descartar_envio(p_envio uuid)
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
  if v_envio.status not in ('falhou', 'bloqueado') then
    raise exception 'Só dá para editar uma mensagem que não foi enviada.' using errcode = '22023';
  end if;
  update public.envios set status = 'descartado' where id = p_envio;
  return jsonb_build_object('envio_id', p_envio, 'texto', v_envio.texto);
end;
$$;
revoke all on function public.descartar_envio(uuid) from public, anon, authenticated;
grant execute on function public.descartar_envio(uuid) to authenticated;

-- Entrega: devolve também o número desta tentativa.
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
  return jsonb_build_object('ok', true, 'tentativa', v_envio.tentativas + 1, 'tipo', v_canal.tipo, 'texto', v_envio.texto, 'chat_id', v_chat, 'sessao', v_canal.sessao,
                            'url_base', v_canal.url_base, 'segredo_api_ref', v_canal.segredo_api_ref);
end;
$$;
