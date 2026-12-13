-- P4 · Ferramentas da IA e chave modo_encaminhamento. Usa o relógio real (empresa aberta 24 h).

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin.a@teste.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'v1.a@teste.local'),
  ('00000000-0000-0000-0000-00000000000b', 'admin.b@teste.local');
update public.perfis set nome = 'Gustavo Lima' where id = '00000000-0000-0000-0000-0000000000a2';

insert into public.empresas (id, nome, slug, atraso_abertura_min) values
  ('10000000-0000-0000-0000-00000000000a', 'Empresa A', 'empresa-a', 0),
  ('10000000-0000-0000-0000-00000000000b', 'Empresa B', 'empresa-b', 0);
insert into public.calendario_expediente (empresa_id, dia_semana, abre, fecha)
select '10000000-0000-0000-0000-00000000000a', d, '00:00', '24:00' from generate_series(1, 7) d;
insert into public.membros (id, empresa_id, usuario_id, papel) values
  ('30000000-0000-0000-0000-0000000000a0', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000a', 'admin'),
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'vendedor'),
  ('30000000-0000-0000-0000-0000000000b0', '10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000b', 'admin');
insert into public.presencas (membro_id, empresa_id, online, modo, ultimo_sinal_em) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', true, 'disponivel', now());
insert into public.canais (id, empresa_id, nome, sessao, url_base, segredo_hmac_ref, segredo_api_ref) values
  ('20000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-00000000000a', 'Loja A', 'sessao_a', 'https://waha.teste', 'WAHA_A_HMAC', 'WAHA_A_API');

-- Cliente chega pelo espelho (LID + telefone), como na EP.
select public.canal_registrar_mensagem('20000000-0000-0000-0000-00000000000a', '{
  "id_externo": "false_255315052380346@lid_AAA", "direcao": "entrada", "origem": "cliente", "tipo": "texto",
  "texto": "Bom dia, tem ração de 15 kg?", "enviada_em": 1796782100, "jids": ["255315052380346@lid", "556599000011@c.us"],
  "telefone": "556599000011", "nome_whatsapp": "Fernanda"}');

-- Modo link (padrão): nada muda.
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null) ->> 'modo') = 'link', 'padrão é o modo link');
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null) ->> 'conversa_encontrada')::boolean, 'acha a conversa pelo LID');
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', '556599000011:7@s.whatsapp.net', null) ->> 'conversa_encontrada')::boolean, 'acha pelo jid do telefone em outro formato');
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', null, '556599000012') ->> 'conversa_encontrada')::boolean = false, 'telefone diferente não acha conversa');
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', null, '556599000011') ->> 'conversa_encontrada')::boolean, 'acha pelo telefone');
select teste.ok(((public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null, '{"assunto":"ração"}')) ->> 'encaminhado')::boolean = false, 'modo link não encaminha');
select teste.ok((select count(*) from public.atendimentos) = 0, 'nenhum atendimento no modo link');

-- Virada: só admin da própria empresa.
select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
do $$
begin
  perform public.definir_modo_encaminhamento('10000000-0000-0000-0000-00000000000a', 'caixa');
  raise exception 'FALHOU: admin B virou a empresa A';
exception when insufficient_privilege then null;
end $$;
reset role;
select teste.entrar('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select teste.recusa($$select public.definir_modo_encaminhamento('10000000-0000-0000-0000-00000000000a', 'caixa')$$, 'vendedor não vira o modo (sem GRANT)');
select teste.recusa($$select public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', null, '556599000011')$$, 'usuário não chama ferramenta da IA');
reset role;
-- (GRANT de definir_modo_encaminhamento fica para depois do deploy; aqui o superusuário faz a virada.)
select teste.entrar('00000000-0000-0000-0000-00000000000a');
select public.definir_modo_encaminhamento('10000000-0000-0000-0000-00000000000a', 'caixa');
select teste.entrar(null);
select teste.ok((select count(*) from public.auditoria where acao = 'empresa.modo_encaminhamento') = 1, 'virada auditada');

-- Modo caixa: encaminha com cartão-resumo, devolve o primeiro nome do vendedor e pausa a IA.
select teste.ok((select r ->> 'situacao' = 'com_vendedor' and r ->> 'vendedor' = 'Gustavo'
  from (select public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null,
        '{"assunto":"ração 15 kg","produto":"Golden 15 kg","quantidade":"2","cidade":"Tangará da Serra"}', 0) r) x), 'encaminha e diz quem vai atender');
select teste.ok((select resumo ->> 'produto' = 'Golden 15 kg' and resumo ->> 'origem' = 'ia' from public.atendimentos), 'cartão-resumo gravado');
select teste.ok((public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null, null) ->> 'repetido')::boolean, 'encaminhar de novo não duplica');
select teste.ok((select count(*) from public.atendimentos) = 1, 'um atendimento só');
select teste.ok((public.ia_situacao('20000000-0000-0000-0000-00000000000a', '255315052380346@lid', null) ->> 'ia_pode_responder')::boolean = false, 'IA pausada com o vendedor atendendo');
select teste.ok((public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', '999@lid', null, null) ->> 'erro') = 'conversa_nao_encontrada', 'cliente desconhecido não quebra');

-- Sem vendedor disponível: fila.
update public.atendimentos set status = 'finalizado', finalizado_em = now();
update public.presencas set online = false;
select teste.ok((public.ia_encaminhar('20000000-0000-0000-0000-00000000000a', null, '556599000011', null) ->> 'situacao') = 'na_fila', 'sem vendedor: na fila');

-- Feedback para a gestão.
select teste.ok((public.ia_registrar_feedback('20000000-0000-0000-0000-00000000000a', null, '556599000011', 'elogio', 'Atendimento ótimo do Gustavo') ->> 'ok')::boolean, 'feedback registrado');
select teste.ok((public.ia_registrar_feedback('20000000-0000-0000-0000-00000000000a', null, '556599000011', 'xingamento', 'x') ->> 'erro') = 'tipo_invalido', 'tipo inválido recusado');
select teste.ok((select count(*) from public.alertas where tipo = 'feedback_cliente') = 1, 'um alerta de feedback');
select teste.ok(jsonb_array_length(public.ia_historico_contato('20000000-0000-0000-0000-00000000000a', null, '556599000011') -> 'atendimentos') = 2, 'histórico com os dois atendimentos');

select teste.entrar('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select teste.ok(teste.contar('public.alertas') = 0, 'admin B não vê o feedback da A');
reset role;
