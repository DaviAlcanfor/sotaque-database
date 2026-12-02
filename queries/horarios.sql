-- Mensagens por hora do dia (Brasília): quando o aluno conversa e quando vale mandar o lembrete.
select extract(hour from occurred_at at time zone interval '-03:00')::int as hour,
       count(*)                                                         as messages
from analytics.events
where event_type = 'message_sent'
group by 1
order by 1;
