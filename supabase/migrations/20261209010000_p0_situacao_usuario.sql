-- P0 · Situação de um e-mail no Auth, usada só pela edge function enviar-convite (chave secreta).
-- 'novo' = sem conta; 'pendente' = conta existe, mas sem nenhum acesso ativo (convite não concluído);
-- 'ativo' = já é membro ativo de alguma empresa ou da equipe S7ven.
-- (O Supabase grava uma senha aleatória no convite, então "ter senha" não serve como critério.)
-- Serve para reenviar o link de criar senha a quem ainda não concluiu o convite. Nunca exposta a anon/authenticated (R-74).
create or replace function public.situacao_usuario_por_email(p_email text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when u.id is null then 'novo'
    when exists (select 1 from public.membros m where m.usuario_id = u.id and m.ativo)
      or exists (select 1 from public.plataforma_usuarios p where p.usuario_id = u.id) then 'ativo'
    else 'pendente'
  end
  from (select 1) x
  left join auth.users u on lower(u.email) = lower(btrim(p_email));
$$;
revoke all on function public.situacao_usuario_por_email(text) from public, anon, authenticated;
grant execute on function public.situacao_usuario_por_email(text) to service_role;
