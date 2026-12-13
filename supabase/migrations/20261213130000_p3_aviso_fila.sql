-- P3 · Ajustes do ensaio de 13/12/2026: aviso à gestão quando um cliente fica na fila sem vendedor disponível.
-- Antes, a conversa esperava em silêncio até alguém ficar disponível.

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
alter table public.alertas add constraint alertas_tipo_check check (tipo in ('atraso_primeira_resposta', 'mencao', 'fila_sem_vendedor'));

-- Relógio (a cada minuto): atrasos de primeira resposta, fila e aviso de fila sem vendedor. Idempotente.
create or replace function public.processar_prazos(p_momento timestamptz default now())
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_a record;
  v_at public.atendimentos;
  v_escolha record;
  v_alertas integer := 0;
  v_transferidos integer := 0;
  v_distribuidos integer := 0;
  v_n integer;
  v_empresa uuid;
begin
  -- 1) Atraso da primeira resposta (R-25): alerta uma vez por atribuição e transfere se houver outro elegível.
  for v_a in
    select a.id, a.empresa_id from public.atendimentos a
    where a.status = 'em_atendimento' and a.resposta_atribuicao_em is null and a.prazo_resposta_em <= p_momento
    order by a.prazo_resposta_em
  loop
    perform app.travar_empresa(v_a.empresa_id);
    select * into v_at
    from public.atendimentos a
    where a.id = v_a.id and a.status = 'em_atendimento' and a.resposta_atribuicao_em is null and a.prazo_resposta_em <= p_momento
    for update;
    continue when v_at.id is null;

    insert into public.alertas (empresa_id, tipo, chave, atendimento_id, membro_id, detalhes)
    values (v_at.empresa_id, 'atraso_primeira_resposta', 'atraso:' || v_at.id || ':v' || v_at.versao, v_at.id, v_at.responsavel_id,
            jsonb_build_object('prazo', v_at.prazo_resposta_em, 'versao', v_at.versao))
    on conflict (chave) do nothing;
    get diagnostics v_n = row_count;
    v_alertas := v_alertas + v_n;

    select * into v_escolha from app.escolher_vendedor(v_at.id, v_at.responsavel_id, p_momento);
    if v_escolha.membro_id is not null then
      update public.atendimentos set prioridade = least(prioridade + 1, 100) where id = v_at.id;
      perform app.atribuir(v_at.id, v_escolha.membro_id, 'atraso', p_momento);
      v_transferidos := v_transferidos + 1;
    end if;
  end loop;

  -- 2) Fila e fora do expediente (R-26).
  for v_empresa in
    select distinct a.empresa_id from public.atendimentos a where a.status in ('fila', 'fora_expediente')
  loop
    v_distribuidos := v_distribuidos + app.distribuir_fila(v_empresa, p_momento);
  end loop;

  -- 3) Fila sem vendedor: avisa a gestão uma vez quando um cliente espera mais que o prazo de resposta
  --    com a loja distribuindo e ninguém disponível (a gestão pode atribuir na mão pela Caixa).
  insert into public.alertas (empresa_id, tipo, chave, atendimento_id, detalhes)
  select a.empresa_id, 'fila_sem_vendedor', 'fila:' || a.id || ':v' || a.versao, a.id,
         jsonb_build_object('chegou_em', a.chegou_em, 'conversa_id', a.conversa_id)
  from public.atendimentos a
  join public.empresas e on e.id = a.empresa_id
  where a.status = 'fila' and a.chegou_em <= p_momento - make_interval(secs => e.prazo_resposta_seg)
  on conflict (chave) do nothing;
  get diagnostics v_n = row_count;
  v_alertas := v_alertas + v_n;

  return jsonb_build_object('alertas', v_alertas, 'transferidos', v_transferidos, 'distribuidos', v_distribuidos);
end;
$$;
