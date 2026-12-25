-- R-04, R-72, R-73: fixtures exclusivamente locais; transação desfeita pelo runner.
insert into auth.users(id,email) values
('00000000-0000-0000-0000-000000000001','a@teste.local'),
('00000000-0000-0000-0000-000000000002','b@teste.local'),
('00000000-0000-0000-0000-000000000003','sem@teste.local'),
('00000000-0000-0000-0000-000000000004','vendedor@teste.local'),
('00000000-0000-0000-0000-000000000006','admin-sem-s7ven@teste.local');
-- 25/12/2026: ensaio é ferramenta só da equipe S7ven (plataforma). O usuário 1 é da S7ven e admin da loja de ensaio.
insert into public.plataforma_usuarios(usuario_id) values ('00000000-0000-0000-0000-000000000001');
insert into public.empresas(id,nome,slug,atraso_abertura_min) values
('10000000-0000-0000-0000-000000000001','Ensaio A','ensaio-a',0),
('10000000-0000-0000-0000-000000000002','Empresa B','empresa-b',0);
insert into public.membros(id,empresa_id,usuario_id,papel) values
('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','admin'),
('30000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','admin'),
('30000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','vendedor'),
('30000000-0000-0000-0000-000000000006','10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000006','admin');
insert into public.canais(id,empresa_id,nome,tipo,rede,sessao,url_base,segredo_hmac_ref,segredo_api_ref) values
('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','WhatsApp simulado','simulado','whatsapp','ensaio-a','https://teste.local','TESTE','TESTE'),
('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','Instagram simulado','simulado','instagram','ensaio-ig','https://teste.local','TESTE','TESTE');
insert into public.calendario_expediente select '10000000-0000-0000-0000-000000000001',d,'00:00','24:00' from generate_series(1,7) d;
select teste.entrar('00000000-0000-0000-0000-000000000001');
set local role authenticated;
select public.push_inscrever('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
  'https://fcm.googleapis.com/teste-a',repeat('A',87),repeat('B',22));
select public.push_inscrever('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
  'https://fcm.googleapis.com/teste-a',repeat('A',87),repeat('B',22));
select teste.ok(teste.contar('public.push_inscricoes')=1,'inscrição idempotente');
select public.ensaio_iniciar('10000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001',4,0,
 array['20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002']::uuid[]);
select public.ensaio_iniciar('10000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001',4,0,
 array['20000000-0000-0000-0000-000000000001']::uuid[]);
select teste.ok(teste.contar('public.ensaio_lotes')=1 and teste.contar('public.ensaio_itens')=4,'clique repetido não cria outro lote');
select teste.recusa('select * from public.push_outbox','outbox privada inclusive para gestão');
select teste.recusa('select public.ensaio_processar()','app não dispara worker');
select teste.recusa('select public.push_reivindicar()','app não reivindica push');
do $$ begin
  perform public.ensaio_iniciar('10000000-0000-0000-0000-000000000001',gen_random_uuid(),51,0,array['20000000-0000-0000-0000-000000000001']::uuid[]);
  raise exception 'FALHOU: aceitou 51';
exception when invalid_parameter_value then null; end $$;
reset role;
select teste.ok((select count(*) from public.ensaio_itens where chegou_em is not null)=4,'lote imediato chega no clique');
select teste.ok(public.ensaio_processar()=0,'worker repetido não duplica');
select teste.ok((select count(distinct telefone) from public.ensaio_itens)=4,'telefones únicos');
select teste.ok((select count(distinct rede) from public.conversas)=2,'dois canais');
select teste.ok((select count(*) from public.push_outbox)=4,'gestão recebe cada chegada à fila');
select teste.entrar('00000000-0000-0000-0000-000000000001');
set local role authenticated;
select teste.ok((public.ensaio_resumo('50000000-0000-0000-0000-000000000001')->>'chegaram')::int=4,'resumo mostra chegadas');
do $$ declare plano jsonb; tabela text; begin
  foreach tabela in array array['push_inscricoes','ensaio_lotes','ensaio_itens'] loop
    execute format('explain (analyze, format json) select * from public.%I limit 50',tabela) into plano;
    perform teste.ok((plano->0->>'Execution Time')::numeric < 8000,'R-73: leitura com RLS dentro de 8 s: ' || tabela);
    raise notice 'R-73 %: % ms',tabela,plano->0->>'Execution Time';
  end loop;
end $$;
select public.push_foco('40000000-0000-0000-0000-000000000001',true);
reset role;
select teste.ok(jsonb_array_length(public.push_reivindicar())=0,'não envia com app em foco');
select teste.ok((select count(*) from public.push_outbox where resultado='em_foco')=4,'foco suprime eventos');

-- Empresa B, sem vínculo e vendedor: RLS em todas as tabelas novas.
select teste.entrar('00000000-0000-0000-0000-000000000002');
set local role authenticated;
select teste.ok(teste.contar('public.push_inscricoes')=0 and teste.contar('public.ensaio_lotes')=0 and teste.contar('public.ensaio_itens')=0,'B não lê A');
select teste.recusa('select * from public.push_outbox','B não lê outbox');
select teste.recusa($q$select public.ensaio_limpar('10000000-0000-0000-0000-000000000001')$q$,'B não limpa A');
select teste.recusa($q$select public.ensaio_resumo('50000000-0000-0000-0000-000000000001')$q$,'B não lê resumo A');
reset role;
select teste.entrar('00000000-0000-0000-0000-000000000003');
set local role authenticated;
select teste.ok(teste.contar('public.push_inscricoes')=0 and teste.contar('public.ensaio_lotes')=0 and teste.contar('public.ensaio_itens')=0,'sem vínculo não lê');
select teste.recusa('select * from public.push_outbox','sem vínculo não lê outbox');
select teste.recusa($q$select public.push_inscrever('10000000-0000-0000-0000-000000000001',gen_random_uuid(),'https://fcm.googleapis.com/sem',repeat('A',87),repeat('B',22))$q$,'sem vínculo não inscreve');
reset role;
select teste.entrar('00000000-0000-0000-0000-000000000006');
set local role authenticated;
select teste.ok(teste.contar('public.ensaio_lotes')=0 and teste.contar('public.ensaio_itens')=0,'admin que não é da S7ven não lê ensaio');
select teste.recusa($q$select public.ensaio_iniciar('10000000-0000-0000-0000-000000000001',gen_random_uuid(),1,0,array['20000000-0000-0000-0000-000000000001']::uuid[])$q$,'admin que não é da S7ven não cria ensaio');
select teste.recusa($q$select public.ensaio_limpar('10000000-0000-0000-0000-000000000001')$q$,'admin que não é da S7ven não limpa ensaio');
reset role;
select teste.entrar('00000000-0000-0000-0000-000000000004');
set local role authenticated;
select teste.ok(teste.contar('public.ensaio_lotes')=0 and teste.contar('public.ensaio_itens')=0,'vendedor não lê ensaio');
select teste.recusa($q$select public.ensaio_iniciar('10000000-0000-0000-0000-000000000001',gen_random_uuid(),1,0,array['20000000-0000-0000-0000-000000000001']::uuid[])$q$,'vendedor não cria ensaio');
select public.push_inscrever('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000004','https://fcm.googleapis.com/teste-v',repeat('A',87),repeat('B',22));
select teste.ok(teste.contar('public.push_inscricoes')=1,'cada usuário só lê própria inscrição');
reset role;
select teste.entrar(null);
set local role anon;
select teste.recusa('select * from public.push_inscricoes','anônimo não lê inscrições');
select teste.recusa('select * from public.push_outbox','anônimo não lê outbox');
select teste.recusa('select * from public.ensaio_lotes','anônimo não lê lotes');
select teste.recusa('select * from public.ensaio_itens','anônimo não lê itens');
reset role;

-- Distribuição, lease, retry, token antigo e remoção 410.
select teste.entrar('00000000-0000-0000-0000-000000000001');
select public.push_foco('40000000-0000-0000-0000-000000000001',false);
insert into public.presencas(membro_id,empresa_id,online,ultimo_sinal_em) values
('30000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001',true,now());
select app.distribuir_fila('10000000-0000-0000-0000-000000000001',now());
select set_config('teste.push',public.push_reivindicar()::text,true);
select teste.ok(jsonb_array_length(current_setting('teste.push')::jsonb)=3,'vendedor recebe três atribuições dentro da capacidade');
select teste.ok(jsonb_array_length(public.push_reivindicar())=0,'lease impede dupla reivindicação');
select public.push_concluir((current_setting('teste.push')::jsonb->0->>'id')::uuid,gen_random_uuid(),201);
select teste.ok((select count(*) from public.push_outbox where resultado='aceito')=0,'token errado não conclui');
select public.push_concluir((current_setting('teste.push')::jsonb->0->>'id')::uuid,(current_setting('teste.push')::jsonb->0->>'token')::uuid,500);
select teste.ok((select count(*) from public.push_outbox where resultado='falha_500')=1,'falha fica para nova tentativa');
update public.push_outbox set disponivel_em=now() where resultado='falha_500';
select set_config('teste.retry',public.push_reivindicar()::text,true);
select teste.ok(jsonb_array_length(current_setting('teste.retry')::jsonb)=1,'retry reivindica só a falha');
select public.push_concluir((current_setting('teste.push')::jsonb->0->>'id')::uuid,(current_setting('teste.push')::jsonb->0->>'token')::uuid,201);
select teste.ok((select count(*) from public.push_outbox where resultado='aceito')=0,'token da tentativa anterior não conclui retry');
select public.push_concluir((current_setting('teste.retry')::jsonb->0->>'id')::uuid,(current_setting('teste.retry')::jsonb->0->>'token')::uuid,201);
select teste.ok((select count(*) from public.push_outbox where resultado='aceito')=1,'retry confirmado');
select public.push_concluir((current_setting('teste.push')::jsonb->1->>'id')::uuid,(current_setting('teste.push')::jsonb->1->>'token')::uuid,410);
select teste.ok((select count(*) from public.push_inscricoes)=1,'410 remove inscrição expirada');

select teste.entrar('00000000-0000-0000-0000-000000000004');
select public.push_inscrever('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000004','https://fcm.googleapis.com/teste-v-novo',repeat('A',87),repeat('B',22));
select teste.entrar('00000000-0000-0000-0000-000000000001');
select app.ensaio_criar(i.canal_id,i.telefone,i.nome,'Mais uma dúvida','teste-mensagem')
  from public.ensaio_itens i join public.atendimentos a on a.id=i.atendimento_id where a.responsavel_id is not null limit 1;
select teste.ok((select count(*) from public.push_outbox q join public.push_inscricoes s on s.id=q.inscricao_id
  where q.tipo='mensagem' and s.usuario_id='00000000-0000-0000-0000-000000000004')=1,'mensagem só ao responsável');
select teste.ok((select count(*) from public.push_outbox q join public.push_inscricoes s on s.id=q.inscricao_id
  where q.tipo='mensagem' and s.usuario_id='00000000-0000-0000-0000-000000000001')=0,'gestão não recebe mensagem atribuída');
select public.criar_nota((select conversa_id from public.ensaio_itens order by id limit 1),'@vendedor pode conferir?',array['30000000-0000-0000-0000-000000000004']::uuid[]);
select teste.ok((select count(*) from public.push_outbox where tipo='mencao')=1,'menção apenas ao mencionado');
insert into public.alertas(empresa_id,tipo,chave,atendimento_id,membro_id) select empresa_id,'atraso_primeira_resposta','teste-push-atraso',id,responsavel_id
 from public.atendimentos where responsavel_id is not null limit 1;
select teste.ok((select count(*) from public.push_outbox q join public.push_inscricoes s on s.id=q.inscricao_id
  where q.tipo='atraso_primeira_resposta' and s.usuario_id='00000000-0000-0000-0000-000000000001')=1,'alerta só à gestão');
update public.membros set ativo=false where id='30000000-0000-0000-0000-000000000004';
select teste.ok(jsonb_array_length(public.push_reivindicar())=1,'vínculo revogado bloqueia mensagem e menção; só gestão recebe alerta');
select teste.ok((select count(*) from public.push_outbox where resultado='sem_acesso')=2,'sem acesso não entrega');
update public.membros set ativo=true where id='30000000-0000-0000-0000-000000000004';

-- Agendamento continua no banco; limpeza cancela o que ainda não chegou.
set local role authenticated;
select public.ensaio_iniciar('10000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002',3,10,
 array['20000000-0000-0000-0000-000000000001']::uuid[]);
reset role;
select teste.ok(public.ensaio_processar()=0 and (select count(*) from public.ensaio_itens where lote_id='50000000-0000-0000-0000-000000000002' and chegou_em is not null)=1,'só primeiro cliente está no horário');
set local role authenticated;
select teste.ok(public.ensaio_limpar('10000000-0000-0000-0000-000000000001')=5,'limpeza encerra todos os abertos');
select teste.ok(public.ensaio_limpar('10000000-0000-0000-0000-000000000001')=0,'limpeza idempotente');
reset role;
select teste.ok(public.ensaio_processar()=0,'cancelados não chegam depois da limpeza');
update public.canais set tipo='waha' where id='20000000-0000-0000-0000-000000000002';
set local role authenticated;
select teste.recusa($q$select public.ensaio_limpar('10000000-0000-0000-0000-000000000001')$q$,'nem canal real inativo permite limpeza');
reset role;
