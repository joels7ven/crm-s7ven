-- Ajudantes dos testes (schema teste). Só existem no banco de teste.
create schema if not exists teste;
grant usage on schema teste to anon, authenticated;

create or replace function teste.ok(p_condicao boolean, p_mensagem text)
returns void language plpgsql as $$
begin
  if p_condicao is distinct from true then
    raise exception 'FALHOU: %', p_mensagem;
  end if;
end $$;

-- Conta linhas visíveis para o papel atual (respeita RLS).
create or replace function teste.contar(p_tabela text)
returns bigint language plpgsql as $$
declare n bigint;
begin
  execute format('select count(*) from %s', p_tabela) into n;
  return n;
end $$;

-- Verifica que um comando é recusado (permissão ou RLS).
create or replace function teste.recusa(p_sql text, p_mensagem text)
returns void language plpgsql as $$
declare linhas bigint;
begin
  begin
    execute p_sql;
    get diagnostics linhas = row_count;
  exception when insufficient_privilege then
    return;
  end;
  if linhas > 0 then
    raise exception 'FALHOU (deveria recusar): % — % linha(s) afetada(s)', p_mensagem, linhas;
  end if;
end $$;

grant execute on all functions in schema teste to anon, authenticated;

-- Entra como um usuário (papel authenticated) ou como anônimo, até o fim da transação.
create or replace function teste.entrar(p_usuario uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_usuario::text, ''), true);
  perform set_config('statement_timeout', '8s', true);
end $$;
