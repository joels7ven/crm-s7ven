-- P2 · Relógio da distribuição: processar_prazos a cada minuto (R-25, R-26, R-34).
-- Aplicar SÓ na ativação da P2+P3. No PostgreSQL de teste (sem pg_cron) o bloco é pulado.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'p2-processar-prazos';
    perform cron.schedule('p2-processar-prazos', '* * * * *', 'select public.processar_prazos()');
  end if;
end $$;
