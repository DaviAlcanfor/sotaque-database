-- Views para o BI. As janelas ("últimos 30 dias") contam a partir de analytics.as_of().
-- Ativo = mandou mensagem, revisou cartão ou fez missão.

-- Atividade por dia.
create or replace view analytics.v_daily_activity as
select day,
       count(distinct user_id) filter (where messages + cards_reviewed + missions > 0) as dau,
       sum(messages)                                                                   as messages,
       round(100.0 * sum(audio_messages) / nullif(sum(messages), 0), 1)                as audio_pct,
       sum(corrections)                                                                as corrections,
       round(1.0 * sum(corrections) / nullif(sum(messages), 0), 3)                     as corrections_per_message,
       sum(cards_reviewed)                                                             as cards_reviewed,
       round(100.0 * sum(cards_correct) / nullif(sum(cards_reviewed), 0), 1)           as card_accuracy_pct,
       sum(missions)                                                                   as missions
from analytics.user_daily
group by day;

-- DAU, WAU e MAU de cada dia, e a "aderência" (DAU/MAU): quanto do mês volta todo dia.
create or replace view analytics.v_active_users as
with active as (
    select distinct user_id, day
    from analytics.user_daily
    where messages + cards_reviewed + missions > 0
),
days as (
    select generate_series(min(day), max(day), interval '1 day')::date as day from active
)
select d.day,
       count(distinct a.user_id) filter (where a.day = d.day)     as dau,
       count(distinct a.user_id) filter (where a.day > d.day - 7) as wau,
       count(distinct a.user_id)                                  as mau,
       round(100.0 * count(distinct a.user_id) filter (where a.day = d.day)
             / nullif(count(distinct a.user_id), 0), 1)           as stickiness_pct
from days d
join active a on a.day between d.day - 29 and d.day
group by d.day;

-- Idiomas nos últimos 30 dias.
create or replace view analytics.v_language_mix as
select language,
       count(distinct user_id)                                   as learners,
       sum(messages)                                             as messages,
       round(100.0 * sum(messages) / sum(sum(messages)) over (), 1) as messages_pct
from analytics.user_daily
where day > analytics.as_of() - 30
group by language;

-- Canal de entrada de cada aluno e quanto ele conversa.
create or replace view analytics.v_channel_mix as
select u.first_channel                                   as channel,
       count(distinct u.user_id)                         as users,
       coalesce(sum(d.messages), 0)                      as messages,
       round(1.0 * coalesce(sum(d.messages), 0) / count(distinct u.user_id), 1) as messages_per_user
from analytics.users u
left join analytics.user_daily d using (user_id)
group by u.first_channel;

-- Erros mais comuns por idioma nos últimos 30 dias (categoria vem do tutor em properties.category).
create or replace view analytics.v_top_mistakes as
with c as (
    select language, properties ->> 'category' as category, count(*) as corrections
    from analytics.events
    where event_type = 'correction_shown'
      and occurred_at >= (analytics.as_of() - 29)::timestamp at time zone interval '-03:00'
    group by 1, 2
)
select language,
       category,
       corrections,
       round(100.0 * corrections / sum(corrections) over (partition by language), 1) as share_pct,
       row_number() over (partition by language order by corrections desc)            as rank
from c;

-- Nível atual de cada aluno por idioma (o último nível visto num evento).
create or replace view analytics.v_level_distribution as
with latest as (
    select distinct on (user_id, language) user_id, language, level
    from analytics.events
    where level is not null and language is not null
    order by user_id, language, occurred_at desc
)
select language, level, count(*) as learners
from latest
group by language, level;

-- Funil da primeira semana, só com coortes que já completaram 14 dias.
create or replace view analytics.v_onboarding_funnel as
with cohort as (
    select u.user_id, analytics.local_day(u.signed_up_at) as d0
    from analytics.users u
    where u.signed_up_at is not null
      and analytics.local_day(u.signed_up_at) <= analytics.as_of() - 14
),
flags as (
    select c.user_id,
           exists (select 1 from analytics.events e
                   where e.user_id = c.user_id and e.event_type = 'onboarding_done')           as onboarded,
           exists (select 1 from analytics.user_daily d
                   where d.user_id = c.user_id and d.messages > 0)                            as messaged,
           (select count(*) from analytics.user_daily d
             where d.user_id = c.user_id and d.day between c.d0 + 1 and c.d0 + 7)             as days_week1,
           exists (select 1 from analytics.user_daily d
                   where d.user_id = c.user_id and d.day between c.d0 + 8 and c.d0 + 14)      as active_week2
    from cohort c
),
steps (step_order, step, users) as (
    select 1, 'Cadastro',                      count(*)                                  from flags
    union all select 2, 'Terminou o onboarding', count(*) filter (where onboarded)       from flags
    union all select 3, 'Mandou a 1ª mensagem',  count(*) filter (where messaged)        from flags
    union all select 4, 'Voltou 2+ dias na 1ª semana', count(*) filter (where days_week1 >= 2) from flags
    union all select 5, 'Ativo na 2ª semana',    count(*) filter (where active_week2)    from flags
)
select step_order, step, users,
       round(100.0 * users / nullif(first_value(users) over (order by step_order), 0), 1) as pct_of_signups
from steps;

-- Streaks em faixas. Quem não praticou ontem nem hoje está com streak zerado.
create or replace view analytics.v_streaks as
with s as (
    select case when last_active_day >= analytics.as_of() - 1 then current_streak else 0 end as streak
    from analytics.users
)
select case
           when streak = 0  then '0'
           when streak < 3  then '1–2'
           when streak < 7  then '3–6'
           when streak < 14 then '7–13'
           when streak < 30 then '14–29'
           else '30+'
       end                as bucket,
       min(streak)        as sort_key,
       count(*)           as users
from s
group by 1;

-- Painel de cima: uma linha com os números principais. Materializada porque junta tudo;
-- atualize com: call analytics.refresh_kpis();
drop materialized view if exists analytics.mv_kpis;
create materialized view analytics.mv_kpis as
with r as (
    select n, round(avg(rate_pct), 1) as rate
    from (values (1), (7), (30)) as t(n),
         lateral analytics.retention(n) rr
    where rr.cohort_week >= analytics.as_of() - 7 * 8
    group by n
),
last7 as (
    select sum(messages) as messages,
           round(100.0 * sum(audio_messages) / nullif(sum(messages), 0), 1)      as audio_pct,
           round(100.0 * sum(cards_correct) / nullif(sum(cards_reviewed), 0), 1) as accuracy_pct
    from analytics.user_daily
    where day > analytics.as_of() - 7
)
select analytics.as_of()                                    as as_of,
       (select count(*) from analytics.users)               as total_users,
       analytics.active_users(analytics.as_of(), 1)         as dau,
       analytics.active_users(analytics.as_of(), 7)         as wau,
       analytics.active_users(analytics.as_of(), 30)        as mau,
       (select rate from r where n = 1)                     as d1_pct,
       (select rate from r where n = 7)                     as d7_pct,
       (select rate from r where n = 30)                    as d30_pct,
       last7.messages                                       as messages_7d,
       last7.audio_pct                                      as audio_pct_7d,
       last7.accuracy_pct                                   as card_accuracy_pct_7d
from last7;

create unique index if not exists mv_kpis_as_of on analytics.mv_kpis (as_of);
