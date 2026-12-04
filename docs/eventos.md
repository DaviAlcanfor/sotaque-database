# Eventos

Cada linha de `analytics.events` é uma coisa que aconteceu com um aluno. Os serviços gravam; ninguém altera.

| Evento | Quem emite | Quando | `properties` |
|---|---|---|---|
| `signed_up` | agents (chat), core-api (app) | primeiro idioma escolhido por um número novo; cadastro no app | — |
| `onboarding_done` | agents | aluno escolheu idioma e nível | — |
| `message_sent` | gateway | aluno mandou mensagem | `kind`: `text` ou `audio`; `chars` ou `seconds` |
| `correction_shown` | agents | tutor corrigiu um erro | `category`: tipo do erro, ex. `tempo verbal` |
| `card_reviewed` | agents | aluno respondeu um cartão | `correct`: `true` ou `false` |
| `mission_completed` | agents | aluno respondeu a missão do dia | — |
| `level_up` | agents | nível subiu | `from`, `to` |
| `live_call` | core-api (app) | aluno desligou uma chamada ao vivo | `seconds`, `turns` (falas do aluno) |

Colunas comuns: `user_id`, `occurred_at`, `channel` (`whatsapp`, `telegram`, `app`, `web`), `language` e `level` (quando fazem sentido).

## Regras

- **`user_id` é pseudônimo.** Nunca telefone, chatId completo, e-mail ou texto da conversa. Os serviços mandam o id do canal (o mesmo que o gateway usa com o agents) e o core-api grava só um HMAC dele (`analytics/events.py:pseudonym` no core-api). Para `forget_user`, calcule o pseudônimo pelo core-api.
- **`properties` não leva conteúdo.** Tamanho da mensagem sim, a mensagem não. Áudio nunca.
- **Evento novo** entra na lista do `check` em `sql/01_schema.sql`, nesta tabela e, se for prática do aluno, no trigger `analytics.on_event`.
- **Exclusão:** `call analytics.forget_user('<id>')` apaga tudo do aluno. Os eventos com mais de 18 meses saem com `call analytics.purge_events()`; os agregados diários ficam.

## Quem já emite

- **core-api (canal `app`):** `signed_up`, `onboarding_done` (primeira matrícula no idioma), `level_up`, `message_sent` (texto ou áudio, com o tamanho), `correction_shown` (categoria), `card_reviewed` e `live_call`. Grava direto, num savepoint: se a tabela faltar, o aluno não percebe e o erro vai para o log.
- **agents (canais `whatsapp` e `telegram`):** `signed_up` (primeiro idioma escolhido), `onboarding_done`, `message_sent`, `correction_shown`, `card_reviewed`, `mission_completed` e `level_up`, por `POST /api/v1/internal/events` no core-api (`X-Internal-Key`, até 500 por chamada), depois de responder ao aluno. Precisa de `CORE_API_URL` no agents.
- **Gateways:** não emitem. Não guardam estado, então não sabem se o número é novo; quem sabe é o agents.

## Deploy

O core-api não cria o schema: aplique `sql/01` a `05` uma vez no Postgres do core-api (Railway), na ordem, e de novo a cada mudança aqui (os arquivos são idempotentes). Sem o schema, o core-api segue funcionando e só perde os eventos.
