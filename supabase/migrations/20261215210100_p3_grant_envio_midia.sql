-- GRANT depois do deploy do frontend com anexos (R-74).
grant execute on function public.enviar_midia(uuid, integer, uuid, text, text, text, text, bigint, text) to authenticated;
