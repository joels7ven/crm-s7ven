-- P1 · Libera as funções do painel para usuários logados, DEPOIS do deploy do frontend (R-74).
-- Aplicado pelo Claude. Cada função confere plataforma/admin por dentro.
grant execute on function public.plataforma_criar_canal_waha(uuid, text, text, text, text, text) to authenticated;
grant execute on function public.plataforma_definir_canal_ativo(uuid, boolean) to authenticated;
grant execute on function public.saude_canais(uuid) to authenticated;
