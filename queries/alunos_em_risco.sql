-- Alunos com streak de 7+ dias que ainda não praticaram hoje: candidatos ao lembrete da noite.
-- (O envio respeita a allowlist e o horário de lembrete do aluno; isto só lista.)
select user_id, current_streak, longest_streak, last_active_day, first_language
from analytics.users
where current_streak >= 7
  and last_active_day = analytics.as_of() - 1
order by current_streak desc;
