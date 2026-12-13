-- Ativação separada: requer pg_cron. No PostgreSQL de teste não agenda.
do $$ begin
  if exists(select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('p3-ensaio-massa','* * * * *','select public.ensaio_processar()');
  end if;
end $$;
