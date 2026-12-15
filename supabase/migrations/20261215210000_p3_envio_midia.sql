-- P3 · Envio de mídia pela Caixa: foto, vídeo, documento e áudio gravado (pedido do Joel, 15/12/2026).
-- O app sobe o arquivo no bucket privado `midia` em <empresa>/<conversa>/envio-<uuid>.<ext> e chama enviar_midia.
-- A edge function enviar-mensagem gera uma URL assinada curta e entrega à WAHA (sendImage, sendVideo, sendFile, sendVoice).

alter table public.envios
  add column if not exists tipo text not null default 'texto' check (tipo in ('texto', 'imagem', 'video', 'audio', 'documento')),
  add column if not exists midia_path text,
  add column if not exists midia_mime text,
  add column if not exists midia_nome text,
  add column if not exists midia_tamanho bigint;

do $$
declare r record;
begin
  for r in select c.conname from pg_constraint c
           where c.conrelid = 'public.envios'::regclass and c.contype = 'c'
             and pg_get_constraintdef(c.oid) like '%btrim(texto)%' loop
    execute format('alter table public.envios drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.envios add constraint envios_conteudo_check check (
  (tipo = 'texto' and length(btrim(texto)) between 1 and 4096 and midia_path is null)
  or (tipo <> 'texto' and midia_path is not null and length(texto) <= 1024)
);

-- Envia um arquivo já gravado no Storage. Mesmas regras do texto (responsável + versão, R-24) e chave idempotente.
create or replace function public.enviar_midia(p_atendimento uuid, p_versao integer, p_chave uuid, p_tipo text,
  p_path text, p_mime text, p_nome text, p_tamanho bigint, p_legenda text default null)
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
  v_legenda text := coalesce(btrim(p_legenda), '');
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
  if p_tipo not in ('imagem', 'video', 'audio', 'documento') then
    raise exception 'Tipo de arquivo inválido.' using errcode = '22023';
  end if;
  if p_tamanho is null or p_tamanho <= 0 or p_tamanho > 16 * 1024 * 1024 then
    raise exception 'Arquivo grande demais (máximo 16 MB).' using errcode = '22023';
  end if;
  if (p_tipo = 'imagem' and p_mime not in ('image/jpeg', 'image/png', 'image/webp'))
     or (p_tipo = 'video' and p_mime not in ('video/mp4', 'video/3gpp'))
     or (p_tipo = 'audio' and split_part(p_mime, ';', 1) not in ('audio/ogg', 'audio/webm', 'audio/mpeg', 'audio/mp4', 'audio/aac'))
     or (p_tipo = 'documento' and coalesce(p_mime, '') = '') then
    raise exception 'Formato de arquivo não aceito para %.', p_tipo using errcode = '22023';
  end if;
  if length(v_legenda) > 1024 then
    raise exception 'Legenda longa demais (máximo 1.024 caracteres).' using errcode = '22023';
  end if;

  select * into v_a from public.atendimentos where id = p_atendimento for update;
  if v_a.id is null then
    raise exception 'Atendimento não encontrado.' using errcode = '42501';
  end if;
  select m.id into v_eu from public.membros m
  where m.id = v_a.responsavel_id and m.usuario_id = (select auth.uid()) and m.ativo;
  if v_eu is null or v_a.status not in ('em_atendimento', 'aguardando_cliente') then
    raise exception 'Este atendimento não está com você. O envio foi bloqueado.' using errcode = '42501';
  end if;
  if v_a.versao <> p_versao then
    raise exception 'Este atendimento mudou enquanto você escrevia. Atualize a tela.' using errcode = '40001';
  end if;
  -- O arquivo precisa estar na pasta desta conversa (o Storage confere quem gravou).
  if p_path is null or p_path not like v_a.empresa_id::text || '/' || v_a.conversa_id::text || '/envio-%' then
    raise exception 'Arquivo fora da pasta da conversa.' using errcode = '42501';
  end if;

  select * into v_conversa from public.conversas where id = v_a.conversa_id;
  insert into public.envios (empresa_id, canal_id, conversa_id, atendimento_id, versao_atendimento, autor_membro_id, chave, texto, assinatura,
                             tipo, midia_path, midia_mime, midia_nome, midia_tamanho)
  values (v_a.empresa_id, v_conversa.canal_id, v_a.conversa_id, v_a.id, v_a.versao, v_eu, p_chave, v_legenda, app.assinatura_do_membro(v_eu),
          p_tipo, p_path, p_mime, left(coalesce(nullif(btrim(p_nome), ''), 'arquivo'), 200), p_tamanho)
  returning * into v_envio;
  return jsonb_build_object('envio_id', v_envio.id, 'status', v_envio.status, 'repetido', false);
end;
$$;
revoke all on function public.enviar_midia(uuid, integer, uuid, text, text, text, text, bigint, text) from public, anon, authenticated;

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
  return jsonb_build_object('ok', true, 'tentativa', v_envio.tentativas + 1, 'tipo', v_canal.tipo, 'texto', case when v_envio.tipo = 'audio' then v_envio.texto
                                                 when v_envio.tipo <> 'texto' and btrim(v_envio.texto) = '' then rtrim(coalesce(v_envio.assinatura, ''), chr(10))
                                                 else coalesce(v_envio.assinatura, '') || v_envio.texto end,
                            'envio_tipo', v_envio.tipo, 'midia_path', v_envio.midia_path, 'midia_mime', v_envio.midia_mime, 'midia_nome', v_envio.midia_nome, 'chat_id', v_chat, 'sessao', v_canal.sessao,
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
      and (new.texto in (e.texto, coalesce(e.assinatura, '') || e.texto)
           or (e.tipo <> 'texto' and new.tipo = e.tipo))
      and e.criado_em >= now() - interval '10 minutes'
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
    if v_envio.assinatura is not null and new.texto in (v_envio.assinatura || v_envio.texto, rtrim(v_envio.assinatura, chr(10))) then
      new.texto := nullif(v_envio.texto, '');
    end if;
  end if;
  return new;
end;
$$;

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
                                  autor_membro_id, envio_id, midia_status, midia_path, midia_mime, midia_nome, midia_bytes)
    values (v_envio.empresa_id, v_envio.canal_id, v_envio.conversa_id, v_envio.id_externo, 'saida', 'vendedor', v_envio.tipo,
            nullif(v_envio.texto, ''), now(), v_envio.autor_membro_id, v_envio.id,
            case when v_envio.tipo = 'texto' then 'nenhuma' else 'ok' end, v_envio.midia_path, v_envio.midia_mime, v_envio.midia_nome, v_envio.midia_tamanho)
    on conflict (canal_id, id_externo) do update
      set origem = 'vendedor', autor_membro_id = excluded.autor_membro_id, envio_id = excluded.envio_id,
          midia_status = case when excluded.midia_path is not null then 'ok' else public.mensagens.midia_status end,
          midia_path = coalesce(excluded.midia_path, public.mensagens.midia_path),
          midia_mime = coalesce(excluded.midia_mime, public.mensagens.midia_mime),
          midia_nome = coalesce(excluded.midia_nome, public.mensagens.midia_nome)
    returning (xmax = 0) into v_nova;
    update public.conversas
    set total_mensagens = total_mensagens + case when v_nova then 1 else 0 end,
        ultima_mensagem_em = greatest(ultima_mensagem_em, now()),
        ultima_previa = left(case v_envio.tipo when 'texto' then v_envio.texto
                                               when 'audio' then '🎤 Áudio'
                                               when 'imagem' then '📷 ' || coalesce(nullif(v_envio.texto, ''), 'Foto')
                                               when 'video' then '🎥 ' || coalesce(nullif(v_envio.texto, ''), 'Vídeo')
                                               else '📄 ' || coalesce(v_envio.midia_nome, 'Documento') end, 140),
        ultima_origem = 'vendedor'
    where id = v_envio.conversa_id;
  end if;
  return jsonb_build_object('ok', true, 'status', 'enviado');
end;
$$;

-- Quem atende a conversa pode gravar arquivos na pasta dela (só com nome envio-*).
do $$
begin
  if to_regclass('storage.objects') is not null then
    execute $p$drop policy if exists midia_enviar on storage.objects$p$;
    execute $p$
      create policy midia_enviar on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'midia'
        and (storage.filename(name)) like 'envio-%'
        and (
          (storage.foldername(name))[1] = any (array(select e::text from app.empresas_com_papel(array['admin', 'gestor']) e))
          or (storage.foldername(name))[2] = any (array(select c::text from app.conversas_do_vendedor() c))
        )
      )
    $p$;
  end if;
end $$;
