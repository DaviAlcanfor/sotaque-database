-- Dados FICTÍCIOS para o BI e para testar as views. Nada aqui veio de aluno real.
-- Determinístico (setseed): rodar de novo gera os mesmos alunos, terminando ontem.
--
-- Modelo:
--   800 alunos cadastrados nos últimos 120 dias, com mais cadastros perto de hoje (crescimento).
--   Cada aluno tem um engajamento e entre 0 e 1. A chance de praticar no dia d depois do cadastro
--   cai com o tempo, devagar para quem tem e alto (quem engaja fica).
--   16% não terminam o onboarding e somem. Erros por mensagem caem com o nível.

select setseed(0.42);

drop table if exists pg_temp.fake_users, pg_temp.fake_days, pg_temp.fake_events;

create temp table fake_users as
select 'u' || lpad(n::text, 5, '0')                               as user_id,
       current_date - 1 - floor(power(r_day, 1.6) * 120)::int     as signup_day,
       case when r_lang < .38 then 'en' when r_lang < .60 then 'es' when r_lang < .74 then 'fr'
            when r_lang < .85 then 'it' when r_lang < .94 then 'zh' else 'ar' end as language,
       case when r_chan < .82 then 'whatsapp' else 'telegram' end as channel,
       case when r_lvl < .45 then 'A1' when r_lvl < .75 then 'A2'
            when r_lvl < .92 then 'B1' else 'B2' end              as level,
       e,
       r_onb < .84                                                as onboarded,
       r_hour
from (
    select g as n, random() as r_hour, random() as r_day, random() as r_lang, random() as r_chan,
           random() as r_lvl, random() as e, random() as r_onb
    from generate_series(1, 800) g
) base;

-- Dias em que cada aluno praticou, com horário (picos de manhã, almoço e noite) e nível do dia.
alter table fake_users add column signup_at timestamptz;
update fake_users set signup_at = (signup_day + time '09:00' + r_hour * interval '13 hours') at time zone interval '-03:00';

create temp table fake_days as
select u.user_id, u.language, u.channel, u.e, d, u.signup_day + d as day,
       case when d >= 35 and u.e > .6 then
           case u.level when 'A1' then 'A2' when 'A2' then 'B1' else 'B2' end
       else u.level end                                                           as level,
       u.level                                                                    as start_level,
       case when d = 0 then u.signup_at + interval '5 minutes' else
       ((u.signup_day + d) + make_time((array[7, 8, 12, 13, 19, 20, 21, 22])[1 + floor(random() * 8)::int],
                                       floor(random() * 50)::int, 0))
           at time zone interval '-03:00' end                                   as t0
from fake_users u
cross join lateral generate_series(0, (current_date - 1) - u.signup_day) d
where u.onboarded
  and (d = 0 or random() < least(.92, (.30 + .65 * u.e) * exp(-d / (4 + 70 * u.e * u.e)) + .04 * u.e));

create temp table fake_events (
    user_id text, occurred_at timestamptz, event_type text, channel text,
    language char(2), level char(2), properties jsonb
);

-- Cadastro e onboarding.
insert into fake_events
select user_id, signup_at, 'signed_up', channel, language, level, '{}'
from fake_users;

insert into fake_events
select user_id, occurred_at + interval '4 minutes', 'onboarding_done', channel, language, level, '{}'
from fake_events f
where event_type = 'signed_up'
  and (select onboarded from fake_users u where u.user_id = f.user_id);

-- Mensagens: 22% em áudio.
insert into fake_events
select fd.user_id, fd.t0 + interval '10 minutes' + k * interval '70 seconds', 'message_sent', fd.channel, fd.language, fd.level,
       case when random() < .22
            then jsonb_build_object('kind', 'audio', 'seconds', 3 + floor(random() * 25)::int)
            else jsonb_build_object('kind', 'text', 'chars', 8 + floor(random() * 90)::int) end
from fake_days fd
cross join lateral generate_series(1, 3 + floor(random() * (4 + 14 * fd.e))::int) k;

-- Correções: a chance cai com o nível; a categoria segue os erros típicos de brasileiros em cada idioma.
insert into fake_events
select m.user_id, m.occurred_at + interval '20 seconds', 'correction_shown', m.channel, m.language, m.level,
       jsonb_build_object('category', (case m.language
           when 'en' then array['tempo verbal', 'preposição', 'artigo', 'falso cognato', 'ordem das palavras']
           when 'es' then array['falso cognato', 'ser ou estar', 'preposição', 'gênero', 'tempo verbal']
           when 'fr' then array['gênero', 'tempo verbal', 'acento', 'concordância', 'preposição']
           when 'it' then array['preposição', 'gênero', 'dupla consoante', 'concordância', 'tempo verbal']
           when 'zh' then array['tom', 'classificador', 'ordem das palavras', 'partícula', 'vocabulário']
           else           array['gênero', 'vogal longa', 'artigo al-', 'concordância', 'raiz']
       end)[1 + floor(power(random(), 1.7) * 5)::int])
from fake_events m
where m.event_type = 'message_sent'
  and random() < case m.level when 'A1' then .42 when 'A2' then .32 when 'B1' then .22 else .14 end;

-- Revisão de cartões: acerta mais quem tem nível maior e quem engaja.
insert into fake_events
select fd.user_id, fd.t0 + k * interval '25 seconds', 'card_reviewed', fd.channel, fd.language, fd.level,
       jsonb_build_object('correct', random() < .55 + .08 * (array_position(array['A1', 'A2', 'B1', 'B2'], fd.level) - 1) + .15 * fd.e)
from fake_days fd
cross join lateral generate_series(1, floor(random() * (3 + 9 * fd.e))::int) k;

-- Missão do dia.
insert into fake_events
select user_id, t0 + interval '30 minutes', 'mission_completed', channel, language, level, '{}'
from fake_days
where random() < .3 + .35 * e;

-- Subida de nível no 35º dia, para quem praticou nesse dia.
insert into fake_events
select user_id, t0 + interval '31 minutes', 'level_up', channel, language, level,
       jsonb_build_object('from', start_level, 'to', level)
from fake_days
where d = 35 and level <> start_level;

-- Em ordem de tempo, como chegariam de verdade (o trigger do streak depende disso).
insert into analytics.events (user_id, occurred_at, event_type, channel, language, level, properties)
select user_id, occurred_at, event_type, channel, language, level, properties
from fake_events
order by occurred_at;

drop table pg_temp.fake_users, pg_temp.fake_days, pg_temp.fake_events;

call analytics.refresh_kpis();
