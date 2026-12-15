-- GRANT depois do deploy do frontend da Caixa final (R-74).
grant execute on function public.definir_aguardando(uuid, integer, boolean), public.salvar_resposta_rapida(uuid, uuid, text, text),
  public.remover_resposta_rapida(uuid), public.configurar_assinatura(uuid, boolean, text), public.definir_nome_exibicao(uuid, text),
  public.editar_contato(uuid, text) to authenticated;
