-- P0 · Libera as funções da P0 para usuários logados (R-74).
-- Em produção, aplicar SOMENTE depois do deploy do frontend que usa estas funções (ver docs/runbooks/P0-fundacao.md).
-- Anônimo continua sem acesso. As permissões de verdade ficam dentro de cada função (admin, plataforma).
grant execute on function public.plataforma_criar_empresa(text, text, text) to authenticated;
grant execute on function public.convidar_membro(uuid, text, text) to authenticated;
grant execute on function public.cancelar_convite(uuid) to authenticated;
grant execute on function public.aceitar_convites() to authenticated;
grant execute on function public.alterar_papel_membro(uuid, text) to authenticated;
grant execute on function public.definir_membro_ativo(uuid, boolean) to authenticated;
