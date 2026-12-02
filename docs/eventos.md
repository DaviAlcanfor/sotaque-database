# Eventos

Cada linha de `analytics.events` é uma coisa que aconteceu com um aluno. Os serviços gravam; ninguém altera.

| Evento | Quem emite | Quando | `properties` |
|---|---|---|---|
| `signed_up` | gateway | primeira mensagem de um número novo | — |
| `onboarding_done` | agents | aluno escolheu idioma e nível | — |
| `message_sent` | gateway | aluno mandou mensagem | `kind`: `text` ou `audio`; `chars` ou `seconds` |
| `correction_shown` | agents | tutor corrigiu um erro | `category`: tipo do erro, ex. `tempo verbal` |
| `card_reviewed` | agents | aluno respondeu um cartão | `correct`: `true` ou `false` |
| `mission_completed` | agents | aluno respondeu a missão do dia | — |
| `level_up` | agents | nível subiu | `from`, `to` |

Colunas comuns: `user_id`, `occurred_at`, `channel` (`whatsapp`, `telegram`, `app`, `web`), `language` e `level` (quando fazem sentido).

## Regras

- **`user_id` é pseudônimo.** Nunca telefone, chatId completo, e-mail ou texto da conversa. O gateway manda o mesmo id que já usa com o agents.
- **`properties` não leva conteúdo.** Tamanho da mensagem sim, a mensagem não. Áudio nunca.
- **Evento novo** entra na lista do `check` em `sql/01_schema.sql`, nesta tabela e, se for prática do aluno, no trigger `analytics.on_event`.
- **Exclusão:** `call analytics.forget_user('<id>')` apaga tudo do aluno. Os eventos com mais de 18 meses saem com `call analytics.purge_events()`; os agregados diários ficam.

## Ainda não emitido

Hoje nenhum serviço grava eventos: o BI roda com o seed fictício (`seeds/fake_events.sql`). O próximo passo é o core-api receber eventos num endpoint interno (`POST /internal/events`, autenticado entre serviços) e os gateways e o agents chamarem esse endpoint. Assim o agents continua sem acesso ao banco do core-api.
