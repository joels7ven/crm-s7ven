-- Tempo real: avisos e ensaio sem esperar o relógio de 1 minuto.
-- 1) Cada aviso novo na fila do push chama o disparo na hora (pg_net é assíncrono e só sai depois do commit).
--    O cron de 1 minuto continua como reserva para novas tentativas.
create or replace function app.push_disparar_agora() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform app.push_disparar();
  exception when others then
    null; -- Sem Vault configurado (ex.: ambiente de teste): o cron tenta depois.
  end;
  return null;
end $$;
revoke all on function app.push_disparar_agora() from public, anon, authenticated;
drop trigger if exists push_outbox_disparar on public.push_outbox;
create trigger push_outbox_disparar after insert on public.push_outbox
  for each statement execute function app.push_disparar_agora();

-- 2) Ensaio em massa: o lote imediato chega no mesmo clique.
create or replace function public.ensaio_iniciar(p_empresa uuid, p_chave uuid, p_quantidade integer, p_minutos integer, p_canais uuid[]) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_usuario uuid := auth.uid(); v_id bigint; i integer; v_canal uuid; v_tel text;
  v_frases text[] := array['Bom dia, tem ração para cachorro adulto?', 'Vocês entregam sal mineral na fazenda?',
  'Preciso de ração para gato castrado.', 'Tem sementes de capim para pastagem?', 'Qual o horário do banho e tosa?',
  'Quero um bebedouro para as galinhas.', 'Tem coleira para cachorro pequeno?', 'Gostaria de comprar adubo para a horta.'];
  v_nomes text[] := array['Ana','Bruno','Carla','Diego','Elisa','Fábio','Gabriela','Hugo'];
begin
  if not app.tem_papel(p_empresa,array['admin','gestor']) then raise exception 'Só a gestão pode iniciar ensaios.' using errcode = '42501'; end if;
  perform app.travar_empresa(p_empresa);
  perform app.exigir_empresa_ensaio(p_empresa);
  if p_chave is null or p_quantidade is null or p_quantidade not between 1 and 50 or p_minutos is null or p_minutos not between 0 and 120
    or coalesce(cardinality(p_canais),0) not between 1 and 50 then raise exception 'Informe de 1 a 50 clientes e até 120 minutos.' using errcode = '22023'; end if;
  if exists(select 1 from unnest(p_canais) c where not exists(select 1 from public.canais k where k.id = c and k.empresa_id = p_empresa and k.tipo = 'simulado' and k.ativo and k.rede in ('whatsapp','instagram'))) then
    raise exception 'Escolha canais simulados desta empresa.' using errcode = '42501';
  end if;
  if exists(select 1 from public.ensaio_lotes where id = p_chave) then
    if not exists(select 1 from public.ensaio_lotes where id = p_chave and empresa_id = p_empresa and criado_por = v_usuario) then
      raise exception 'Ensaio de outra pessoa.' using errcode = '42501'; end if;
    return p_chave;
  end if;
  insert into public.ensaio_lotes(id,empresa_id,criado_por,quantidade,minutos) values(p_chave,p_empresa,v_usuario,p_quantidade,p_minutos);
  for i in 1..p_quantidade loop
    v_canal := p_canais[1 + (i-1) % cardinality(p_canais)];
    v_id := nextval(pg_get_serial_sequence('public.ensaio_itens','id'));
    -- Prefixo não roteável + sequência global: não colide com telefones reais ou outros lotes.
    v_tel := '000' || lpad(v_id::text,12,'0');
    insert into public.ensaio_itens(id,lote_id,empresa_id,canal_id,previsto_em,telefone,nome,texto) overriding system value
    values(v_id,p_chave,p_empresa,v_canal,now() + make_interval(secs => case when p_quantidade = 1 then 0 else (i-1)*p_minutos*60.0/(p_quantidade-1) end),
      v_tel,v_nomes[1+(i-1)%8] || ' Ensaio ' || v_id,v_frases[1+(i-1)%8]);
  end loop;
  perform app.registrar_auditoria(p_empresa,'ensaio.iniciar','ensaio',p_chave::text,null,jsonb_build_object('quantidade',p_quantidade,'minutos',p_minutos));
  -- Clientes do mesmo minuto chegam já; os espaçados ficam com o relógio (a cada 10 s).
  perform public.ensaio_processar();
  return p_chave;
end $$;
revoke all on function public.ensaio_iniciar(uuid,uuid,integer,integer,uuid[]) from public, anon;
grant execute on function public.ensaio_iniciar(uuid,uuid,integer,integer,uuid[]) to authenticated;

-- 3) Relógio do ensaio a cada 10 segundos (lotes espaçados no tempo).
do $$ begin
  if exists(select 1 from pg_extension where extname = 'pg_cron') then
    execute $q$select cron.alter_job(jobid, schedule := '10 seconds') from cron.job where jobname = 'p3-ensaio-massa'$q$;
  end if;
end $$;
