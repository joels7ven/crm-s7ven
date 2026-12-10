-- P3 · Liberação das funções da caixa para usuários logados (R-74).
-- Aplicar SÓ depois do deploy do frontend da P3 (protocolo de ativação, lote P2+P3).
grant execute on function public.enviar_mensagem(uuid, integer, text, uuid) to authenticated;
grant execute on function public.reenviar_mensagem(uuid) to authenticated;
grant execute on function public.criar_nota(uuid, text, uuid[]) to authenticated;
grant execute on function public.definir_tema_empresa(uuid, text) to authenticated;
grant execute on function public.definir_meu_tema(text) to authenticated;
grant execute on function public.ensaio_mensagem_cliente(uuid, text, text, text) to authenticated;
