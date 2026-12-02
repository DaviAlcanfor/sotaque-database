-- Matriz de retenção: % de cada coorte semanal ativa em cada semana depois do cadastro (semana 0 a 8).
with cohort as (
    select user_id, date_trunc('week', analytics.local_day(signed_up_at))::date as cohort_week,
           analytics.local_day(signed_up_at) as d0
    from analytics.users
    where signed_up_at is not null
),
activity as (
    select distinct c.cohort_week, c.user_id, (d.day - c.d0) / 7 as week_n
    from cohort c
    join analytics.user_daily d using (user_id)
    where d.messages + d.cards_reviewed + d.missions > 0
)
select c.cohort_week,
       count(distinct c.user_id) as users,
       round(100.0 * count(distinct a.user_id) filter (where a.week_n = 1) / count(distinct c.user_id), 1) as w1,
       round(100.0 * count(distinct a.user_id) filter (where a.week_n = 2) / count(distinct c.user_id), 1) as w2,
       round(100.0 * count(distinct a.user_id) filter (where a.week_n = 4) / count(distinct c.user_id), 1) as w4,
       round(100.0 * count(distinct a.user_id) filter (where a.week_n = 8) / count(distinct c.user_id), 1) as w8
from cohort c
left join activity a using (cohort_week, user_id)
group by c.cohort_week
order by c.cohort_week;
