<div align="center">

<a href="https://davialcanfor.github.io/sotaque-site/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/DaviAlcanfor/sotaque-design-system/main/brand/sotaque-logo-reverse.svg">
    <img src="https://raw.githubusercontent.com/DaviAlcanfor/sotaque-design-system/main/brand/sotaque-logo.svg" alt="Sotaque" width="260">
  </picture>
</a>

# sotaque-database

**Schema de análise, views, triggers, procedures e dados fictícios para o BI.**

![PostgreSQL 16](https://img.shields.io/badge/PostgreSQL_16-12372F?logo=postgresql&logoColor=white) ![SQL](https://img.shields.io/badge/SQL-12372F) [![License MIT](https://img.shields.io/badge/License_MIT-F4B331)](LICENSE)

Parte do Sotaque, tutor de idiomas para brasileiros:<br>
[core-api](https://github.com/DaviAlcanfor/sotaque-core-api) · [agents](https://github.com/DaviAlcanfor/sotaque-agents) · [channels](https://github.com/DaviAlcanfor/sotaque-channels) · [app](https://github.com/DaviAlcanfor/sotaque-app) · **database** · [design-system](https://github.com/DaviAlcanfor/sotaque-design-system) · [site](https://github.com/DaviAlcanfor/sotaque-site)

</div>

---

## Sobre

O banco de análise do Sotaque e a documentação dos bancos de produto. As tabelas do app continuam nas migrações de cada serviço (Django no core-api, Alembic no agents); aqui fica o schema `analytics`, que mede como o app está indo: eventos de uso, agregados diários, retenção, funil e as views que alimentam o BI.

Hoje os números vêm de **dados fictícios** (`seeds/fake_events.sql`): 800 alunos inventados, com crescimento, abandono e erros típicos de cada idioma. Nenhum serviço grava eventos ainda.

## O que tem aqui

| Pasta | Conteúdo |
|---|---|
| `sql/` | O schema `analytics`, em ordem: tabelas, funções, triggers, views e procedures. Idempotente |
| `seeds/` | Os dados fictícios, em SQL e determinísticos |
| `queries/` | Consultas de análise: retenção por coorte, alunos em risco, erros por nível, horários |
| `tests/` | Testes em SQL do streak, dos contadores, do bloqueio de alteração, da retenção e da LGPD |
| `scripts/check.py` | Sobe um Postgres temporário, aplica tudo, testa e confere as views |
| `docs/` | [Modelo de dados](docs/modelo.md) dos três bancos e [catálogo de eventos](docs/eventos.md) |

## Peças do banco

- **Triggers:** cada evento atualiza o aluno, os contadores do dia e o streak (`analytics.on_event`). Outro trigger deixa `analytics.events` só de inserção.
- **Funções:** `analytics.retention(n)` (retenção no dia N por coorte semanal), `analytics.active_users(dia, janela)` (DAU, WAU, MAU) e `analytics.local_day` (dia de Brasília).
- **Views:** atividade diária, usuários ativos e aderência, idiomas, canais, erros mais comuns, níveis, funil da primeira semana, streaks e o painel `mv_kpis` (materializado).
- **Procedures:** `refresh_kpis()`, `forget_user(id)` (LGPD) e `purge_events(intervalo)` (retenção de 18 meses).

## Como usar

```sh
uv run scripts/check.py                     # Postgres temporário: aplica, testa e mostra os KPIs
uv run scripts/check.py --export bi.json    # também grava os dados das views
```

Não precisa instalar Postgres: o script usa o `pgserver`, um Postgres 16 embutido. Para aplicar num banco de verdade, rode os arquivos de `sql/` em ordem (`psql -f`). O seed só deve ir para banco de teste.

## Licença

Código sob a licença MIT ([LICENSE](LICENSE)).

<div align="center">

Feito por [Davi Alcanfor](https://github.com/DaviAlcanfor)

</div>
