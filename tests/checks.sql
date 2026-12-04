-- Testes do schema de análise. Rodam num banco vazio (antes do seed); cada bloco falha com exception.
-- Usam um aluno de teste em 2020 e apagam tudo no fim com forget_user, que também fica testado.

-- Streak: três dias seguidos dão 3; um buraco zera para 1; o recorde fica 3. Correção do tutor não conta.
do $$
declare u analytics.users;
begin
    insert into analytics.events (user_id, occurred_at, event_type, channel, language) values
        ('t-streak', '2020-03-01 10:00-03', 'signed_up',        'whatsapp', 'fr'),
        ('t-streak', '2020-03-01 10:05-03', 'message_sent',     'whatsapp', 'fr'),
        ('t-streak', '2020-03-01 23:50-03', 'message_sent',     'whatsapp', 'fr'),  -- mesmo dia em Brasília (já é dia 2 em UTC)
        ('t-streak', '2020-03-02 09:00-03', 'card_reviewed',    'whatsapp', 'fr'),
        ('t-streak', '2020-03-03 20:00-03', 'mission_completed','whatsapp', 'fr'),
        ('t-streak', '2020-03-06 08:00-03', 'correction_shown', 'whatsapp', 'fr');
    select * into u from analytics.users where user_id = 't-streak';
    assert u.current_streak = 3, format('streak esperado 3, veio %s', u.current_streak);
    assert u.last_active_day = '2020-03-03', 'correção do tutor não pode contar como dia praticado';

    insert into analytics.events (user_id, occurred_at, event_type, channel, language)
    values ('t-streak', '2020-03-06 08:01-03', 'message_sent', 'whatsapp', 'fr');
    select * into u from analytics.users where user_id = 't-streak';
    assert u.current_streak = 1 and u.longest_streak = 3, format('depois do buraco: %s/%s', u.current_streak, u.longest_streak);
end $$;

-- Contadores do dia: duas mensagens no dia 1 (uma em áudio), cartão certo no dia 2.
do $$
declare d analytics.user_daily;
begin
    insert into analytics.events (user_id, occurred_at, event_type, channel, language, properties) values
        ('t-daily', '2020-03-01 12:00-03', 'message_sent',  'telegram', 'zh', '{"kind": "audio", "seconds": 5}'),
        ('t-daily', '2020-03-01 12:01-03', 'message_sent',  'telegram', 'zh', '{"kind": "text", "chars": 10}'),
        ('t-daily', '2020-03-01 12:02-03', 'card_reviewed', 'telegram', 'zh', '{"correct": true}'),
        ('t-daily', '2020-03-01 12:03-03', 'card_reviewed', 'telegram', 'zh', '{"correct": false}'),
        ('t-daily', '2020-03-01 12:04-03', 'live_call',     'app',      'zh', '{"seconds": 95, "turns": 4}');
    select * into d from analytics.user_daily where user_id = 't-daily' and day = '2020-03-01';
    assert d.messages = 2 and d.audio_messages = 1, 'mensagens do dia erradas';
    assert d.live_calls = 1, 'chamada ao vivo do dia errada';
    assert d.cards_reviewed = 2 and d.cards_correct = 1, 'cartões do dia errados';
end $$;

-- Só de inserção: apagar ou alterar evento direto tem de falhar.
do $$
begin
    begin
        delete from analytics.events where user_id = 't-streak';
        raise exception 'delete deveria ter falhado';
    exception when insufficient_privilege then null;
    end;
    begin
        update analytics.events set channel = 'web' where user_id = 't-streak';
        raise exception 'update deveria ter falhado';
    exception when insufficient_privilege then null;
    end;
end $$;

-- Retenção: o aluno de teste voltou no dia 1 (2020-03-02).
do $$
declare r record;
begin
    select * into r from analytics.retention(1) where cohort_week = '2020-02-24';
    assert r.cohort_size = 1 and r.retained = 1, format('retenção D1: %s', r);
end $$;

-- LGPD: forget_user apaga o aluno de todas as tabelas.
call analytics.forget_user('t-streak');
call analytics.forget_user('t-daily');
do $$
begin
    assert not exists (select 1 from analytics.events), 'sobrou evento depois do forget_user';
    assert not exists (select 1 from analytics.users), 'sobrou aluno depois do forget_user';
    assert not exists (select 1 from analytics.user_daily), 'sobrou dia depois do forget_user';
end $$;
