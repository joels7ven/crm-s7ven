-- P3 · O token do disparo de push passa a existir só no Vault (gerado pelo banco, ninguém vê).
-- A função enviar-push confere o token chamando esta função, em vez de comparar com um secret copiado à mão.
create or replace function public.push_token_confere(p_token text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_token text;
begin
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'push_dispatch_token';
  return v_token is not null and length(v_token) >= 32 and p_token is not null
    and extensions.digest(p_token, 'sha256') = extensions.digest(v_token, 'sha256');
end;
$$;
revoke all on function public.push_token_confere(text) from public, anon, authenticated;
grant execute on function public.push_token_confere(text) to service_role;
