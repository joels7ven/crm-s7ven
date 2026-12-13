-- P4 · Ferramentas da IA (R-50 a R-52, R-60) e chave de virada `modo_encaminhamento` (escopo v1.1 §P4).
-- A IA (n8n) nunca lê tabelas: chama a edge function `ia-ferramentas`, que usa estas funções com a chave secreta.
-- A conversa é achada pelo canal + endereço do WhatsApp (chatId/LID) ou telefone que o n8n já tem.
-- `modo_encaminhamento = link` (padrão): nada muda no atendimento da EP. `caixa`: a IA entrega ao vendedor pela Caixa.

alter table public.empresas
  add column if not exists modo_encaminhamento text not null default 'link' check (modo_encaminhamento in ('link', 'caixa'));
comment on column public.empresas.modo_encaminhamento is 'link: a IA manda o link do vendedor (modelo antigo). caixa: a IA encaminha pela Caixa do Chat Closer. Voltar para link desfaz a virada em segundos.';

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
alter table public.alertas add constraint alertas_tipo_check
  check (tipo in ('atraso_primeira_resposta', 'mencao', 'fila_sem_vendedor', 'feedback_cliente'));

-- Acha a conversa do cliente no canal: primeiro pelo endereço do WhatsApp, depois pelo telefone.
create or replace function app.ia_conversa(p_canal uuid, p_jid text, p_telefone text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_jid text := lower(btrim(coalesce(p_jid, '')));
  v_tel text := regexp_replace(coalesce(p_telefone, ''), '\D', '', 'g');
  v_id uuid;
begin
  -- "5565...@s.whatsapp.net" e "5565...:12@c.us" viram "5565...@c.us" (mesma forma do espelho).
  v_jid := regexp_replace(v_jid, '(:\d+)?@(s\.whatsapp\.net|c\.us)$', '@c.us');
  if v_jid <> '' then
    select c.id into v_id
    from public.contato_identidades i
    join public.conversas c on c.contato_id = i.contato_id and c.canal_id = i.canal_id
    where i.canal_id = p_canal and i.jid = v_jid
    limit 1;
  end if;
  if v_id is null and v_tel <> '' then
    select c.id into v_id
    from public.conversas c
    join public.contatos ct on ct.id = c.contato_id
    where c.canal_id = p_canal and ct.telefone = v_tel
    limit 1;
  end if;
  return v_id;
end;
$$;
revoke all on function app.ia_conversa(uuid, text, text) from public, anon, authenticated;

-- Situação para a IA decidir antes de responder (chamada a cada mensagem).
create or replace function public.ia_situacao(p_canal uuid, p_jid text, p_telefone text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_canal public.canais;
  v_modo text;
  v_conversa uuid;
  v_exp record;
  v_pode jsonb := jsonb_build_object('pode', true);
begin
  select * into v_canal from public.canais where id = p_canal;
  if v_canal.id is null then
    return jsonb_build_object('ok', false, 'erro', 'canal_nao_encontrado');
  end if;
  select e.modo_encaminhamento into v_modo from public.empresas e where e.id = v_canal.empresa_id;
  select * into v_exp from public.status_expediente(v_canal.empresa_id, now());
  v_conversa := app.ia_conversa(p_canal, p_jid, p_telefone);
  -- No modo link nada muda para a IA: o fluxo antigo continua decidindo sozinho.
  if v_modo = 'caixa' and v_conversa is not null then
    v_pode := public.ia_pode_responder(v_conversa, now());
  end if;
  return jsonb_build_object(
    'ok', true,
    'modo', v_modo,
    'conversa_encontrada', v_conversa is not null,
    'ia_pode_responder', coalesce((v_pode ->> 'pode')::boolean, true),
    'motivo_pausa', v_pode ->> 'motivo',
    'loja_aberta', v_exp.aberta,
    'proxima_abertura', v_exp.proxima_abertura,
    'feriado', v_exp.feriado
  );
end;
$$;

-- Encaminhar para a equipe com o cartão-resumo. No modo link não faz nada e avisa a IA.
create or replace function public.ia_encaminhar(
  p_canal uuid, p_jid text, p_telefone text, p_resumo jsonb default null, p_prioridade integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_canal public.canais;
  v_modo text;
  v_conversa uuid;
  v_r jsonb;
  v_nome text;
  v_exp record;
begin
  select * into v_canal from public.canais where id = p_canal;
  if v_canal.id is null then
    return jsonb_build_object('ok', false, 'erro', 'canal_nao_encontrado');
  end if;
  select e.modo_encaminhamento into v_modo from public.empresas e where e.id = v_canal.empresa_id;
  if v_modo <> 'caixa' then
    return jsonb_build_object('ok', true, 'modo', v_modo, 'encaminhado', false);
  end if;
  v_conversa := app.ia_conversa(p_canal, p_jid, p_telefone);
  if v_conversa is null then
    return jsonb_build_object('ok', false, 'modo', v_modo, 'erro', 'conversa_nao_encontrada');
  end if;

  v_r := public.encaminhar_atendimento(
    v_conversa,
    case when jsonb_typeof(p_resumo) = 'object' then p_resumo || jsonb_build_object('origem', 'ia', 'gerado_em', now()) end,
    coalesce(p_prioridade, 0), now());

  select coalesce(nullif(split_part(btrim(p.nome), ' ', 1), ''), 'nosso consultor') into v_nome
  from public.membros m join public.perfis p on p.id = m.usuario_id
  where m.id = (v_r ->> 'responsavel_id')::uuid;
  select * into v_exp from public.status_expediente(v_canal.empresa_id, now());

  return jsonb_build_object(
    'ok', true,
    'modo', v_modo,
    'encaminhado', true,
    'repetido', (v_r ->> 'repetido')::boolean,
    'situacao', case v_r ->> 'status'
                  when 'em_atendimento' then 'com_vendedor'
                  when 'aguardando_cliente' then 'com_vendedor'
                  when 'fila' then 'na_fila'
                  else 'fora_do_horario' end,
    'vendedor', v_nome,
    'proxima_abertura', v_exp.proxima_abertura
  );
end;
$$;

-- Elogio, reclamação ou sugestão do cliente para a gestão (substitui o webhook feedback_gestao no modo caixa).
create or replace function public.ia_registrar_feedback(
  p_canal uuid, p_jid text, p_telefone text, p_tipo text, p_texto text, p_contexto text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_canal public.canais;
  v_conversa uuid;
  v_id bigint;
begin
  select * into v_canal from public.canais where id = p_canal;
  if v_canal.id is null then
    return jsonb_build_object('ok', false, 'erro', 'canal_nao_encontrado');
  end if;
  if coalesce(p_tipo, '') not in ('elogio', 'reclamacao', 'critica', 'sugestao') then
    return jsonb_build_object('ok', false, 'erro', 'tipo_invalido');
  end if;
  v_conversa := app.ia_conversa(p_canal, p_jid, p_telefone);
  insert into public.alertas (empresa_id, tipo, chave, detalhes)
  values (v_canal.empresa_id, 'feedback_cliente', 'feedback:' || gen_random_uuid(),
          jsonb_build_object('tipo', p_tipo, 'texto', left(coalesce(p_texto, ''), 2000),
                             'contexto', left(coalesce(p_contexto, ''), 500), 'conversa_id', v_conversa))
  returning id into v_id;
  return jsonb_build_object('ok', true, 'alerta_id', v_id);
end;
$$;

-- Últimos atendimentos do cliente, para a IA dar contexto ("da última vez você falou com o Gustavo").
create or replace function public.ia_historico_contato(p_canal uuid, p_jid text, p_telefone text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_conversa uuid;
begin
  v_conversa := app.ia_conversa(p_canal, p_jid, p_telefone);
  if v_conversa is null then
    return jsonb_build_object('ok', true, 'atendimentos', '[]'::jsonb);
  end if;
  return jsonb_build_object('ok', true, 'atendimentos', coalesce((
    select jsonb_agg(jsonb_build_object(
             'quando', a.chegou_em, 'status', a.status,
             'vendedor', nullif(split_part(btrim(p.nome), ' ', 1), ''),
             'assunto', a.resumo ->> 'assunto') order by a.chegou_em desc)
    from (select * from public.atendimentos where conversa_id = v_conversa order by chegou_em desc limit 5) a
    left join public.membros m on m.id = a.responsavel_id
    left join public.perfis p on p.id = m.usuario_id
  ), '[]'::jsonb));
end;
$$;

-- Virada (e volta) pelo admin da empresa ou pela plataforma, com auditoria.
create or replace function public.definir_modo_encaminhamento(p_empresa uuid, p_modo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_antes text;
begin
  perform app.exigir_admin(p_empresa);
  if p_modo not in ('link', 'caixa') then
    raise exception 'Modo inválido.' using errcode = '22023';
  end if;
  select modo_encaminhamento into v_antes from public.empresas where id = p_empresa;
  update public.empresas set modo_encaminhamento = p_modo where id = p_empresa;
  perform app.registrar_auditoria(p_empresa, 'empresa.modo_encaminhamento', 'empresa', p_empresa::text,
    jsonb_build_object('modo', v_antes), jsonb_build_object('modo', p_modo));
end;
$$;

revoke all on function public.ia_situacao(uuid, text, text) from public, anon, authenticated;
revoke all on function public.ia_encaminhar(uuid, text, text, jsonb, integer) from public, anon, authenticated;
revoke all on function public.ia_registrar_feedback(uuid, text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.ia_historico_contato(uuid, text, text) from public, anon, authenticated;
revoke all on function public.definir_modo_encaminhamento(uuid, text) from public, anon, authenticated;
grant execute on function public.ia_situacao(uuid, text, text) to service_role;
grant execute on function public.ia_encaminhar(uuid, text, text, jsonb, integer) to service_role;
grant execute on function public.ia_registrar_feedback(uuid, text, text, text, text, text) to service_role;
grant execute on function public.ia_historico_contato(uuid, text, text) to service_role;
