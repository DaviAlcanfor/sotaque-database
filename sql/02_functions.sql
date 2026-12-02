-- Funções de apoio, usadas pelos triggers, views e consultas.

-- Dia do evento no horário de Brasília: é o dia que o aluno vê no streak.
-- Offset fixo em vez de 'America/Sao_Paulo': o Brasil não tem horário de verão desde 2019,
-- e assim não dependemos da base de fusos do servidor.
create or replace function analytics.local_day(ts timestamptz) returns date
language sql stable as $$
    select (ts at time zone interval '-03:00')::date
$$;

-- Último dia com dados. As views medem a partir dele, não de current_date, para funcionar com dados antigos ou fictícios.
create or replace function analytics.as_of() returns date
language sql stable as $$
    select max(day) from analytics.user_daily
$$;

-- Alunos ativos (mandaram mensagem, revisaram cartão ou fizeram missão) na janela que termina em p_day.
-- p_window = 1 é DAU, 7 é WAU, 30 é MAU.
create or replace function analytics.active_users(p_day date, p_window int default 1) returns bigint
language sql stable as $$
    select count(distinct user_id)
    from analytics.user_daily
    where day between p_day - (p_window - 1) and p_day
      and messages + cards_reviewed + missions > 0
$$;

-- Retenção no dia N por coorte semanal de cadastro: quem voltou a praticar exatamente N dias depois.
-- Só entram coortes que já tiveram tempo de chegar ao dia N.
create or replace function analytics.retention(p_day int)
returns table (cohort_week date, cohort_size bigint, retained bigint, rate_pct numeric)
language sql stable as $$
    with cohort as (
        select u.user_id,
               analytics.local_day(u.signed_up_at) as d0,
               exists (
                   select 1 from analytics.user_daily ud
                   where ud.user_id = u.user_id
                     and ud.day = analytics.local_day(u.signed_up_at) + p_day
                     and ud.messages + ud.cards_reviewed + ud.missions > 0
               ) as came_back
        from analytics.users u
        where u.signed_up_at is not null
    )
    select date_trunc('week', d0)::date,
           count(*),
           count(*) filter (where came_back),
           round(100.0 * count(*) filter (where came_back) / count(*), 1)
    from cohort
    where d0 + p_day <= analytics.as_of()
    group by 1
    order by 1
$$;
