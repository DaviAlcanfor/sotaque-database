-- Triggers do schema de análise.

-- 1. Cada evento novo atualiza as tabelas derivadas: aluno, contadores do dia e streak.
--    Supõe que os eventos chegam em ordem; um evento atrasado de um dia anterior não mexe no streak.
create or replace function analytics.on_event() returns trigger
language plpgsql as $$
declare
    v_day    date := analytics.local_day(new.occurred_at);
    v_streak int;
begin
    insert into analytics.users as u (user_id, signed_up_at, first_channel, first_language)
    values (new.user_id,
            case when new.event_type = 'signed_up' then new.occurred_at end,
            new.channel,
            new.language)
    on conflict (user_id) do update
        set signed_up_at = coalesce(u.signed_up_at, excluded.signed_up_at);

    if new.language is not null
       and new.event_type in ('message_sent', 'correction_shown', 'card_reviewed', 'mission_completed', 'live_call') then
        insert into analytics.user_daily as d
            (user_id, day, language, messages, audio_messages, corrections, cards_reviewed, cards_correct, missions, live_calls)
        values (
            new.user_id, v_day, new.language,
            case when new.event_type = 'message_sent' then 1 else 0 end,
            case when new.event_type = 'message_sent' and new.properties ->> 'kind' = 'audio' then 1 else 0 end,
            case when new.event_type = 'correction_shown' then 1 else 0 end,
            case when new.event_type = 'card_reviewed' then 1 else 0 end,
            case when new.event_type = 'card_reviewed' and (new.properties ->> 'correct')::boolean then 1 else 0 end,
            case when new.event_type = 'mission_completed' then 1 else 0 end,
            case when new.event_type = 'live_call' then 1 else 0 end)
        on conflict (user_id, day, language) do update set
            messages       = d.messages       + excluded.messages,
            audio_messages = d.audio_messages + excluded.audio_messages,
            corrections    = d.corrections    + excluded.corrections,
            cards_reviewed = d.cards_reviewed + excluded.cards_reviewed,
            cards_correct  = d.cards_correct  + excluded.cards_correct,
            missions       = d.missions       + excluded.missions,
            live_calls     = d.live_calls     + excluded.live_calls;
    end if;

    -- Streak: só conta prática do próprio aluno (a correção vem do tutor).
    if new.event_type in ('message_sent', 'card_reviewed', 'mission_completed', 'live_call') then
        select case
                   when last_active_day = v_day     then current_streak
                   when last_active_day = v_day - 1 then current_streak + 1
                   else 1
               end
          into v_streak
          from analytics.users
         where user_id = new.user_id
           and (last_active_day is null or last_active_day <= v_day);

        if found then
            update analytics.users
               set current_streak  = v_streak,
                   longest_streak  = greatest(longest_streak, v_streak),
                   last_active_day = v_day
             where user_id = new.user_id;
        end if;
    end if;

    return null;
end
$$;

create or replace trigger events_after_insert
    after insert on analytics.events
    for each row execute function analytics.on_event();

-- 2. Eventos são só de inserção. Apagar só pelas procedures de LGPD e retenção (05_procedures.sql),
--    que ligam analytics.allow_purge dentro da própria transação.
create or replace function analytics.guard_events() returns trigger
language plpgsql as $$
begin
    if current_setting('analytics.allow_purge', true) is distinct from 'on' then
        raise exception 'analytics.events é só de inserção (use analytics.forget_user ou analytics.purge_events)'
            using errcode = 'insufficient_privilege';
    end if;

    return case when tg_op = 'DELETE' then old else new end;
end
$$;

create or replace trigger events_append_only
    before update or delete on analytics.events
    for each row execute function analytics.guard_events();

create or replace trigger events_no_truncate
    before truncate on analytics.events
    for each statement execute function analytics.guard_events();
