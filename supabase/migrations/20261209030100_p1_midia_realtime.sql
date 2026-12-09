-- P1 · Bucket privado de mídia e Realtime da caixa espelho.
-- Regras: R-01, R-03, R-04, R-72.
-- Caminho dos arquivos: midia/<empresa_id>/<conversa_id>/<mensagem_id>.<ext>
-- Só a edge function grava (chave secreta). Admin e gestor da empresa leem (URL assinada).
-- Os blocos só rodam onde existem os schemas do Supabase (no PostgreSQL de teste eles são pulados).

do $$
begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public, file_size_limit)
    values ('midia', 'midia', false, 26214400)
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit;

    execute $p$drop policy if exists midia_ler on storage.objects$p$;
    execute $p$
      create policy midia_ler on storage.objects
      for select to authenticated
      using (
        bucket_id = 'midia'
        and (storage.foldername(name))[1] = any (
          array(select e::text from app.empresas_com_papel(array['admin', 'gestor']) e)
        )
      )
    $p$;
  end if;

  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'conversas') then
      execute 'alter publication supabase_realtime add table public.conversas';
    end if;
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'mensagens') then
      execute 'alter publication supabase_realtime add table public.mensagens';
    end if;
  end if;
end $$;
