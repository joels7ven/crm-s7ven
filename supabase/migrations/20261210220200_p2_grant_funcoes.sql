-- P2 · Liberação das funções do painel para usuários logados (R-74).
-- Aplicar SÓ depois do deploy do frontend da P2 (protocolo de ativação).
grant execute on function public.expediente_agora(uuid) to authenticated;
grant execute on function public.salvar_expediente(uuid, jsonb) to authenticated;
grant execute on function public.salvar_feriado(uuid, text, int, int, int) to authenticated;
grant execute on function public.remover_feriado(uuid) to authenticated;
grant execute on function public.salvar_excecao_calendario(uuid, date, text, time, time, text) to authenticated;
grant execute on function public.salvar_escala(uuid, jsonb) to authenticated;
grant execute on function public.salvar_excecao_escala(uuid, text, date, date, time, time, text) to authenticated;
grant execute on function public.remover_excecao_escala(uuid) to authenticated;
grant execute on function public.configurar_distribuicao(uuid, int, int, boolean, boolean) to authenticated;
grant execute on function public.definir_capacidade_membro(uuid, int) to authenticated;
grant execute on function public.definir_presenca(uuid, text, int, text) to authenticated;
grant execute on function public.sinal_presenca(uuid) to authenticated;
grant execute on function public.transferir_atendimento(uuid, integer, uuid) to authenticated;
grant execute on function public.puxar_da_fila(uuid) to authenticated;
grant execute on function public.finalizar_atendimento(uuid, integer) to authenticated;
grant execute on function public.marcar_alerta_lido(bigint) to authenticated;
