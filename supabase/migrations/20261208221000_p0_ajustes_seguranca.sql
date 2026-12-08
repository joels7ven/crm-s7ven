-- P0 · Ajustes após os alertas do Supabase (security/performance advisors) em 08/12/2026.
-- 1) public.rls_auto_enable() vem pronta nos projetos novos (gatilho de evento que liga o RLS nas tabelas novas).
--    Ela continua funcionando como gatilho, mas não deve ser chamável pela API (R-74).
-- 2) Índices nas chaves estrangeiras apontadas pelo alerta de desempenho.

do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    execute 'revoke execute on function public.rls_auto_enable() from public, anon, authenticated';
  end if;
end $$;

create index if not exists auditoria_ator_idx on public.auditoria (ator_id);
create index if not exists empresas_criado_por_idx on public.empresas (criado_por);
