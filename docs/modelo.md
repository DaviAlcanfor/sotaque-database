# Modelo de dados

O Sotaque tem dois bancos de produto, cada um dono das próprias tabelas, e um schema de análise.

| Onde | Dono das tabelas | O que guarda |
|---|---|---|
| Postgres do **core-api** | migrações do Django (`sotaque-core-api`) | conta, idiomas, lições, expressões, matrículas |
| Postgres do **agents** | migrações do Alembic (`sotaque-agents`) | perfil por idioma, histórico da conversa, cartões, missões |
| schema `analytics`, no Postgres do core-api | **este repositório** (`sql/`) | eventos de uso, agregados diários, views do BI |

Regra: tabela de produto muda só por migração no serviço dono. Este repositório documenta essas tabelas (abaixo) mas não as cria nem altera. O que é dele é o schema `analytics`.

## core-api

```mermaid
erDiagram
    accounts_user ||--o{ learning_enrollment : estuda
    catalog_language ||--o{ learning_enrollment : "é estudado em"
    catalog_language ||--o{ catalog_lesson : tem
    catalog_lesson ||--o{ catalog_expression : tem

    accounts_user {
        bigint id PK
        text email UK "login por e-mail"
    }
    catalog_language {
        char2 code PK "en, es, fr, it, zh, ar"
        text name_pt
        text tutor_name
        text text_direction "ltr | rtl"
        text writing_system "latin | different_alphabet"
        bool is_available
    }
    catalog_lesson {
        bigint id PK
        char2 language_id FK
        text slug "único por idioma"
        char2 level "A1..B2"
        bool is_published
    }
    catalog_expression {
        bigint id PK
        bigint lesson_id FK
        text text
        text translation_pt
    }
    learning_enrollment {
        bigint id PK
        bigint user_id FK
        char2 language_id FK "único por aluno"
        char2 level
    }
```

## agents

```mermaid
erDiagram
    users ||--o{ learners : "um perfil por idioma"
    users ||--o{ review_cards : tem
    users ||--o{ missions : recebe
    users ||--o{ chat_messages : conversa

    users {
        text user_id PK "pseudônimo do canal"
        char2 active_language
        bool voice_replies
        text reminder_hours "CSV, ex. 9,19"
    }
    learners {
        text user_id PK
        char2 language PK
        char2 level
        int streak_days
        json pending "pergunta em aberto do tutor"
    }
    review_cards {
        int card_id PK
        text user_id FK
        char2 language
        int box "caixa do Leitner"
        timestamptz due_at
    }
    missions {
        int mission_id PK
        text user_id FK
        date day
        bool answered
    }
    chat_messages {
        int message_id PK
        text user_id FK
        char2 language
        text role "user | assistant"
    }
```

## analytics

```mermaid
erDiagram
    events }o--|| users : "trigger mantém"
    events }o--|| user_daily : "trigger soma"

    events {
        bigint event_id PK
        text user_id "pseudônimo"
        timestamptz occurred_at
        text event_type
        text channel
        char2 language
        char2 level
        jsonb properties
    }
    users {
        text user_id PK
        timestamptz signed_up_at
        text first_channel
        date last_active_day
        int current_streak
        int longest_streak
    }
    user_daily {
        text user_id PK
        date day PK "horário de Brasília"
        char2 language PK
        int messages
        int corrections
        int cards_reviewed
        int missions
    }
```

- `events` é só de inserção. Um trigger bloqueia `update`, `delete` e `truncate`; apagar só por `analytics.forget_user` (LGPD) e `analytics.purge_events` (retenção de 18 meses).
- `users` e `user_daily` são derivadas: o trigger `analytics.on_event` as mantém a cada evento. As views leem delas, não dos eventos brutos, sempre que dá.
- "Ativo" é quem mandou mensagem, revisou cartão ou fez missão. A correção é do tutor e não conta para o streak.
- O dia é o de Brasília (UTC−3 fixo; o Brasil não tem horário de verão desde 2019).

## Por que o analytics fica no Postgres do core-api

O core-api já é o banco central do app e o Railway já o mantém. Um schema separado isola as tabelas de análise sem outro serviço para pagar. Se o volume crescer a ponto de pesar no app, o schema muda para uma réplica de leitura ou um banco próprio sem mudar nenhuma view.
