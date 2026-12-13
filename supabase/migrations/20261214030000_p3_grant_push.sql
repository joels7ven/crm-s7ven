-- Claude aplica somente depois do deploy do app e de enviar-push (R-74).
grant execute on function public.push_inscrever(uuid,uuid,text,text,text), public.push_desinscrever(uuid), public.push_foco(uuid,boolean) to authenticated;
