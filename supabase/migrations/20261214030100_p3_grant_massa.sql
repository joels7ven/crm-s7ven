-- Claude aplica somente depois do deploy do app (R-74).
grant execute on function public.ensaio_iniciar(uuid,uuid,integer,integer,uuid[]), public.ensaio_limpar(uuid), public.ensaio_resumo(uuid) to authenticated;
