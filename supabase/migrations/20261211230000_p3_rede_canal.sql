-- P3 · Canal de cada conversa (WhatsApp, Instagram Direct, Messenger...), para o ícone na Caixa e as métricas por canal.
-- Regra R-17: canal ≠ origem de aquisição. A origem de aquisição entra na P4 (escopo v2 §3.9).

alter table public.canais
  add column if not exists rede text not null default 'whatsapp'
    check (rede in ('whatsapp', 'instagram', 'messenger', 'site', 'email', 'telefone'));
comment on column public.canais.rede is 'Por onde o cliente fala: whatsapp | instagram (Direct) | messenger | site (chat) | email | telefone.';

-- Cópia na conversa: o vendedor não lê a tabela de canais, e a lista/relatórios filtram por canal sem junção.
alter table public.conversas
  add column if not exists rede text not null default 'whatsapp'
    check (rede in ('whatsapp', 'instagram', 'messenger', 'site', 'email', 'telefone'));
comment on column public.conversas.rede is 'Canal da conversa, copiado de canais.rede na criação (R-17).';

update public.conversas c set rede = k.rede from public.canais k where k.id = c.canal_id and c.rede is distinct from k.rede;
create index if not exists conversas_empresa_rede_idx on public.conversas (empresa_id, rede);

create or replace function app.conversa_rede_do_canal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select k.rede into new.rede from public.canais k where k.id = new.canal_id;
  new.rede := coalesce(new.rede, 'whatsapp');
  return new;
end;
$$;
revoke all on function app.conversa_rede_do_canal() from public, anon, authenticated;

drop trigger if exists conversas_rede_do_canal on public.conversas;
create trigger conversas_rede_do_canal
before insert on public.conversas
for each row execute function app.conversa_rede_do_canal();
