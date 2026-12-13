-- P3 · Ensaio agendado e relatório. R-04, R-07, R-24, R-31, R-34, R-72 a R-74.
create table public.ensaio_lotes (
  id uuid primary key, empresa_id uuid not null references public.empresas(id),
  criado_por uuid not null references auth.users(id), criado_em timestamptz not null default now(),
  quantidade integer not null check(quantidade between 1 and 50), minutos integer not null check(minutos between 0 and 120),
  cancelado_em timestamptz
);
create table public.ensaio_itens (
  id bigint generated always as identity primary key,
  lote_id uuid not null references public.ensaio_lotes(id), empresa_id uuid not null references public.empresas(id),
  canal_id uuid not null references public.canais(id), previsto_em timestamptz not null,
  telefone text not null unique, nome text not null, texto text not null,
  conversa_id uuid references public.conversas(id), atendimento_id uuid references public.atendimentos(id),
  chegou_em timestamptz, tentativas integer not null default 0, erro text, cancelado_em timestamptz
);
create index ensaio_itens_pendentes on public.ensaio_itens(previsto_em) where chegou_em is null and cancelado_em is null;
create index ensaio_itens_lote on public.ensaio_itens(lote_id);
alter table public.ensaio_lotes enable row level security;
alter table public.ensaio_itens enable row level security;
revoke all on public.ensaio_lotes, public.ensaio_itens from anon, authenticated;
grant select on public.ensaio_lotes, public.ensaio_itens to authenticated;
create policy ensaio_lotes_gestao on public.ensaio_lotes for select to authenticated
using (empresa_id = any(array(select app.empresas_com_papel(array['admin','gestor']))));
create policy ensaio_itens_gestao on public.ensaio_itens for select to authenticated
using (empresa_id = any(array(select app.empresas_com_papel(array['admin','gestor']))));

create function app.exigir_empresa_ensaio(p_empresa uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  -- Trava alterações concorrentes dos canais até o fim da operação.
  perform 1 from public.empresas where id = p_empresa for update;
  perform 1 from public.canais where empresa_id = p_empresa for share;
  if not exists(select 1 from public.canais where empresa_id = p_empresa and tipo = 'simulado' and ativo)
    or exists(select 1 from public.canais where empresa_id = p_empresa and tipo <> 'simulado') then
    raise exception 'Use uma empresa de ensaio, sem nenhum canal real.' using errcode = '42501';
  end if;
end $$;

-- Núcleo compartilhado com o ensaio individual: a gravação e a distribuição existentes.
create function app.ensaio_criar(p_canal uuid, p_telefone text, p_nome text, p_texto text, p_chave text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_msg jsonb; v_at jsonb;
begin
  if not exists(select 1 from public.canais where id = p_canal and tipo = 'simulado' and ativo) then
    raise exception 'Canal de ensaio indisponível.' using errcode = '42501';
  end if;
  v_msg := public.canal_registrar_mensagem(p_canal, jsonb_build_object(
    'id_externo', 'false_' || p_telefone || '@c.us_SIM' || p_chave,
    'direcao','entrada','origem','cliente','tipo','texto','texto',left(p_texto,4096),
    'enviada_em',extract(epoch from now()),'jids',jsonb_build_array(p_telefone || '@c.us'),
    'telefone',p_telefone,'nome_whatsapp',p_nome));
  v_at := public.encaminhar_atendimento((v_msg->>'conversa_id')::uuid);
  return jsonb_build_object('conversa_id',v_msg->>'conversa_id') || v_at;
end $$;

create or replace function public.ensaio_mensagem_cliente(p_canal uuid, p_telefone text, p_nome text, p_texto text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_empresa uuid; v_tel text := regexp_replace(coalesce(p_telefone,''),'\D','','g');
begin
  select empresa_id into v_empresa from public.canais where id = p_canal and tipo = 'simulado' and ativo;
  if v_empresa is null then
    raise exception 'Só dá para simular clientes num canal de ensaio ativo.' using errcode = '22023';
  end if;
  if not app.tem_papel(v_empresa,array['admin','gestor']) then
    raise exception 'Só a gestão pode simular num canal de ensaio ativo.' using errcode = '42501';
  end if;
  if v_tel !~ '^[0-9]{10,15}$' or nullif(btrim(p_texto),'') is null then
    raise exception 'Informe telefone fictício e mensagem.' using errcode = '22023';
  end if;
  return app.ensaio_criar(p_canal,v_tel,nullif(btrim(p_nome),''),p_texto,replace(gen_random_uuid()::text,'-',''));
end $$;

create function public.ensaio_processar() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; v_msg jsonb; v_total integer := 0;
begin
  -- Um worker por vez; não disputa locks de empresa com outro worker.
  if not pg_try_advisory_xact_lock(hashtextextended('ensaio-processar',0)) then return 0; end if;
  for r in select i.*, l.criado_por from public.ensaio_itens i join public.ensaio_lotes l on l.id = i.lote_id
    where i.chegou_em is null and i.cancelado_em is null and l.cancelado_em is null
      and i.previsto_em <= now() and i.tentativas < 5 order by i.previsto_em limit 100
    for update of i skip locked
  loop
    begin
      perform app.travar_empresa(r.empresa_id);
      perform app.exigir_empresa_ensaio(r.empresa_id);
      if not exists(select 1 from public.membros m join public.empresas e on e.id = m.empresa_id and e.ativa
        where m.usuario_id = r.criado_por and m.empresa_id = r.empresa_id and m.ativo and m.papel in ('admin','gestor')) then
        raise exception 'Criador sem acesso.' using errcode = '42501';
      end if;
      v_msg := app.ensaio_criar(r.canal_id,r.telefone,r.nome,r.texto,r.id::text);
      update public.ensaio_itens set conversa_id = (v_msg->>'conversa_id')::uuid,
        atendimento_id = (select id from public.atendimentos where conversa_id = (v_msg->>'conversa_id')::uuid and status <> 'finalizado'),
        chegou_em = now(), tentativas = tentativas + 1, erro = null where id = r.id;
      v_total := v_total + 1;
    exception when others then
      update public.ensaio_itens set tentativas = tentativas + 1, erro = 'Não foi possível criar este cliente.',
        previsto_em = now() + interval '1 minute' where id = r.id;
    end;
  end loop;
  return v_total;
end $$;

create function public.ensaio_iniciar(p_empresa uuid, p_chave uuid, p_quantidade integer, p_minutos integer, p_canais uuid[]) returns uuid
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
  -- O job processa inclusive o lote imediato, sem depender do navegador.
  return p_chave;
end $$;

create function public.ensaio_limpar(p_empresa uuid) returns integer
language plpgsql security definer set search_path = '' as $$
declare v_total integer;
begin
  if not app.tem_papel(p_empresa,array['admin','gestor']) then raise exception 'Só a gestão pode limpar ensaios.' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('ensaio-processar',0));
  perform app.travar_empresa(p_empresa);
  perform app.exigir_empresa_ensaio(p_empresa);
  update public.ensaio_lotes set cancelado_em = now() where empresa_id = p_empresa and cancelado_em is null;
  update public.ensaio_itens set cancelado_em = now() where empresa_id = p_empresa and chegou_em is null and cancelado_em is null;
  with encerrados as (
    update public.atendimentos set status = 'finalizado', finalizado_em = now(), versao = versao + 1, prazo_resposta_em = null
    where empresa_id = p_empresa and status <> 'finalizado' returning *
  ) insert into public.atribuicoes(empresa_id,atendimento_id,de_membro_id,motivo,versao,ator_id)
    select empresa_id,id,responsavel_id,'finalizado',versao,auth.uid() from encerrados;
  get diagnostics v_total = row_count;
  update public.envios set status = 'bloqueado', erro = 'Ensaio encerrado.' where empresa_id = p_empresa and status = 'pendente';
  perform app.registrar_auditoria(p_empresa,'ensaio.limpar','empresa',p_empresa::text,null,jsonb_build_object('encerrados',v_total));
  return v_total;
end $$;

create function public.ensaio_resumo(p_lote uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_empresa uuid; v_resultado jsonb;
begin
  select empresa_id into v_empresa from public.ensaio_lotes where id = p_lote;
  if v_empresa is null or not app.tem_papel(v_empresa,array['admin','gestor']) then raise exception 'Sem acesso ao ensaio.' using errcode = '42501'; end if;
  select jsonb_build_object('total',count(*),'chegaram',count(i.chegou_em),'cancelados',count(i.cancelado_em),
    'falhas',count(*) filter(where i.erro is not null and i.tentativas >= 5), 'reenvios',coalesce(sum(greatest(i.tentativas-1,0)),0),
    'na_fila',count(*) filter(where a.status in ('fila','fora_expediente')),
    'espera_media',coalesce(round(avg(extract(epoch from (coalesce(t.primeira, a.finalizado_em, now()) - a.chegou_em)))),0),
    'espera_maxima',coalesce(round(max(extract(epoch from (coalesce(t.primeira, a.finalizado_em, now()) - a.chegou_em)))),0))
  into v_resultado from public.ensaio_itens i left join public.atendimentos a on a.id = i.atendimento_id
  left join lateral(select min(criado_em) primeira from public.atribuicoes where atendimento_id = a.id and para_membro_id is not null) t on true
  where i.lote_id = p_lote;
  return v_resultado || jsonb_build_object(
    'atrasos',(select count(*) from public.alertas where tipo in ('atraso_primeira_resposta','fila_sem_vendedor') and atendimento_id in (select atendimento_id from public.ensaio_itens where lote_id = p_lote)),
    'falhas_envio',(select count(*) from public.envios where status = 'falhou' and atendimento_id in (select atendimento_id from public.ensaio_itens where lote_id = p_lote)),
    'reenvios_respostas',(select coalesce(sum(greatest(tentativas-1,0)),0) from public.envios where atendimento_id in (select atendimento_id from public.ensaio_itens where lote_id = p_lote)),
    'vendedores',coalesce((select jsonb_agg(to_jsonb(v)) from (
      select coalesce(p.nome,'Vendedor') nome, count(*) quantidade from public.ensaio_itens i join public.atendimentos a on a.id = i.atendimento_id
      join public.membros m on m.id = a.responsavel_id join public.perfis p on p.id = m.usuario_id
      where i.lote_id = p_lote group by m.id,p.nome
    ) v),'[]'::jsonb));
end $$;
revoke all on function app.exigir_empresa_ensaio(uuid), app.ensaio_criar(uuid,text,text,text,text) from public, anon, authenticated;
revoke all on function public.ensaio_iniciar(uuid,uuid,integer,integer,uuid[]), public.ensaio_processar(), public.ensaio_limpar(uuid), public.ensaio_resumo(uuid) from public, anon, authenticated;
grant execute on function public.ensaio_processar() to service_role;
