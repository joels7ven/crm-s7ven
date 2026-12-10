-- P3 · Canal simulado para o ensaio da equipe (sem WhatsApp de verdade).
-- Um canal do tipo `simulado` nunca fala com a WAHA: a entrega é confirmada na hora
-- (ou falha de propósito quando o texto tem #falha), e a gestão cria mensagens de "clientes" fictícios.

do $$
declare
  r record;
begin
  for r in select c.conname from pg_constraint c
           where c.conrelid = 'public.canais'::regclass and c.contype = 'c' and pg_get_constraintdef(c.oid) like '%''waha''%'
  loop
    execute format('alter table public.canais drop constraint %I', r.conname);
  end loop;
end $$;
alter table public.canais add constraint canais_tipo_check check (tipo in ('waha', 'simulado'));
comment on column public.canais.tipo is 'waha (WhatsApp real) | simulado (ensaio: nada sai para o WhatsApp)';

-- Mensagem de um cliente fictício num canal simulado; já entra na distribuição.
create or replace function public.ensaio_mensagem_cliente(p_canal uuid, p_telefone text, p_nome text, p_texto text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_canal public.canais;
  v_tel text := regexp_replace(coalesce(p_telefone, ''), '\D', '', 'g');
  v_msg jsonb;
  v_at jsonb;
begin
  select * into v_canal from public.canais where id = p_canal;
  if v_canal.id is null or v_canal.tipo <> 'simulado' then
    raise exception 'Só dá para simular clientes num canal de ensaio.' using errcode = '22023';
  end if;
  if not app.tem_papel(v_canal.empresa_id, array['admin', 'gestor']) then
    raise exception 'Apenas admin ou gestor simulam clientes.' using errcode = '42501';
  end if;
  if v_tel !~ '^[0-9]{10,15}$' then
    raise exception 'Telefone fictício inválido (use DDI + DDD + número, ex.: 5565990000001).' using errcode = '22023';
  end if;
  if p_texto is null or length(btrim(p_texto)) = 0 then
    raise exception 'Escreva a mensagem do cliente.' using errcode = '22023';
  end if;

  v_msg := public.canal_registrar_mensagem(p_canal, jsonb_build_object(
    'id_externo', 'false_' || v_tel || '@c.us_SIM' || replace(gen_random_uuid()::text, '-', ''),
    'direcao', 'entrada', 'origem', 'cliente', 'tipo', 'texto', 'texto', left(p_texto, 4096),
    'enviada_em', extract(epoch from now()), 'jids', jsonb_build_array(v_tel || '@c.us'),
    'telefone', v_tel, 'nome_whatsapp', nullif(btrim(coalesce(p_nome, '')), '')));
  v_at := public.encaminhar_atendimento((v_msg ->> 'conversa_id')::uuid);
  return jsonb_build_object('conversa_id', v_msg ->> 'conversa_id') || v_at;
end;
$$;
revoke all on function public.ensaio_mensagem_cliente(uuid, text, text, text) from public, anon, authenticated;
