-- Schema de análise do Sotaque. Vive no mesmo Postgres do core-api, separado das tabelas do Django.
-- Idempotente: pode ser aplicado de novo sem perder dados.

create schema if not exists analytics;

-- Eventos de produto, só de inserção (ver 02_triggers.sql). user_id é pseudônimo: nunca telefone ou e-mail.
create table if not exists analytics.events (
    event_id    bigint generated always as identity primary key,
    user_id     text        not null,
    occurred_at timestamptz not null,
    event_type  text        not null,  -- catálogo no check events_event_type_check, logo abaixo
    channel     text        not null check (channel in ('whatsapp', 'telegram', 'app', 'web')),
    language    char(2),
    level       char(2)     check (level in ('A1', 'A2', 'B1', 'B2')),
    properties  jsonb       not null default '{}'
);

-- Fora do create table para valer também em banco que já existe (o arquivo roda de novo a cada mudança).
alter table analytics.events drop constraint if exists events_event_type_check;
alter table analytics.events add constraint events_event_type_check check (event_type in (
    'signed_up', 'onboarding_done', 'message_sent', 'correction_shown',
    'card_reviewed', 'mission_completed', 'level_up', 'live_call'));

-- BRIN: os eventos chegam em ordem de tempo, então um índice minúsculo resolve filtros por período.
create index if not exists events_occurred_brin on analytics.events using brin (occurred_at);
create index if not exists events_user_time     on analytics.events (user_id, occurred_at);
create index if not exists events_type_time     on analytics.events (event_type, occurred_at);

-- Um aluno visto pela análise. Mantida pelo trigger analytics.on_event.
create table if not exists analytics.users (
    user_id         text primary key,
    signed_up_at    timestamptz,
    first_channel   text,
    first_language  char(2),
    last_active_day date,
    current_streak  int not null default 0,
    longest_streak  int not null default 0
);

-- Uma linha por aluno, dia (horário de Brasília) e idioma. Mantida pelo trigger analytics.on_event.
create table if not exists analytics.user_daily (
    user_id        text    not null,
    day            date    not null,
    language       char(2) not null,
    messages       int     not null default 0,
    audio_messages int     not null default 0,
    corrections    int     not null default 0,
    cards_reviewed int     not null default 0,
    cards_correct  int     not null default 0,
    missions       int     not null default 0,
    primary key (user_id, day, language)
);

alter table analytics.user_daily add column if not exists live_calls int not null default 0;

create index if not exists user_daily_day on analytics.user_daily (day);
