-- Ensaio (simulações) passa a ser ferramenta só da equipe S7ven (papel plataforma), pedido do Joel em 25/12/2026.
-- Antes: admin e gestor da empresa de ensaio. Agora: só plataforma. Continua exigindo empresa de ensaio.

CREATE OR REPLACE FUNCTION public.ensaio_iniciar(p_empresa uuid, p_chave uuid, p_quantidade integer, p_minutos integer, p_canais uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_usuario uuid := auth.uid(); v_id bigint; i integer; v_canal uuid; v_tel text;
  v_frases text[] := array['Bom dia, tem ração para cachorro adulto?', 'Vocês entregam sal mineral na fazenda?',
  'Preciso de ração para gato castrado.', 'Tem sementes de capim para pastagem?', 'Qual o horário do banho e tosa?',
  'Quero um bebedouro para as galinhas.', 'Tem coleira para cachorro pequeno?', 'Gostaria de comprar adubo para a horta.'];
  v_nomes text[] := array['Ana','Bruno','Carla','Diego','Elisa','Fábio','Gabriela','Hugo'];
begin
  if not app.eh_plataforma() then raise exception 'Só a equipe S7ven pode iniciar ensaios.' using errcode = '42501'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.ensaio_limpar(p_empresa uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_total integer;
begin
  if not app.eh_plataforma() then raise exception 'Só a equipe S7ven pode limpar ensaios.' using errcode = '42501'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.ensaio_mensagem_cliente(p_canal uuid, p_telefone text, p_nome text, p_texto text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_empresa uuid; v_tel text := regexp_replace(coalesce(p_telefone,''),'\D','','g');
begin
  select empresa_id into v_empresa from public.canais where id = p_canal and tipo = 'simulado' and ativo;
  if v_empresa is null then
    raise exception 'Só dá para simular clientes num canal de ensaio ativo.' using errcode = '22023';
  end if;
  if not app.eh_plataforma() then
    raise exception 'Só a equipe S7ven pode simular num canal de ensaio ativo.' using errcode = '42501';
  end if;
  if v_tel !~ '^[0-9]{10,15}$' or nullif(btrim(p_texto),'') is null then
    raise exception 'Informe telefone fictício e mensagem.' using errcode = '22023';
  end if;
  return app.ensaio_criar(p_canal,v_tel,nullif(btrim(p_nome),''),p_texto,replace(gen_random_uuid()::text,'-',''));
end $function$;

CREATE OR REPLACE FUNCTION public.ensaio_resumo(p_lote uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_empresa uuid; v_resultado jsonb;
begin
  select empresa_id into v_empresa from public.ensaio_lotes where id = p_lote;
  if v_empresa is null or not app.eh_plataforma() then raise exception 'Sem acesso ao ensaio.' using errcode = '42501'; end if;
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
end $function$;

drop policy if exists ensaio_lotes_gestao on public.ensaio_lotes;
create policy ensaio_lotes_gestao on public.ensaio_lotes for select to authenticated using (app.eh_plataforma());
drop policy if exists ensaio_itens_gestao on public.ensaio_itens;
create policy ensaio_itens_gestao on public.ensaio_itens for select to authenticated using (app.eh_plataforma());
