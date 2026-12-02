-- Correções por mensagem, por idioma e nível, nos últimos 30 dias. Ajuda a calibrar a dificuldade.
select e.language,
       e.level,
       count(*) filter (where e.event_type = 'message_sent')     as messages,
       count(*) filter (where e.event_type = 'correction_shown') as corrections,
       round(1.0 * count(*) filter (where e.event_type = 'correction_shown')
             / nullif(count(*) filter (where e.event_type = 'message_sent'), 0), 2) as corrections_per_message
from analytics.events e
where e.event_type in ('message_sent', 'correction_shown')
  and e.occurred_at >= (analytics.as_of() - 29)::timestamp at time zone interval '-03:00'
group by e.language, e.level
order by e.language, e.level;
