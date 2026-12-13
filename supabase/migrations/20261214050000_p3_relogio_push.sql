-- Ativação pelo Claude, depois de pg_net, deploy e Vault configurados (ver runbook).
-- Nenhum segredo literal no SQL. Não habilita extensões automaticamente.
create function app.push_disparar() returns void language plpgsql security definer set search_path = '' as $$
declare v_url text; v_token text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'push_dispatch_token';
  if v_url is null or v_token is null then raise exception 'Configure o disparo push no Vault.'; end if;
  perform net.http_post(url := v_url, headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' || v_token),
    body := '{}'::jsonb, timeout_milliseconds := 15000);
end $$;
revoke all on function app.push_disparar() from public, anon, authenticated;
do $$ begin
  if exists(select 1 from pg_extension where extname = 'pg_cron') and exists(select 1 from pg_extension where extname = 'pg_net') then
    perform cron.schedule('p3-enviar-push','* * * * *','select app.push_disparar()');
  end if;
end $$;
