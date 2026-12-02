-- Procedures de manutenção. Rode com CALL.

-- Atualiza o painel materializado sem travar quem está lendo.
create or replace procedure analytics.refresh_kpis()
language sql as $$
    refresh materialized view concurrently analytics.mv_kpis;
$$;

-- LGPD, direito de exclusão: apaga tudo do aluno no schema de análise.
create or replace procedure analytics.forget_user(p_user text)
language plpgsql as $$
begin
    perform set_config('analytics.allow_purge', 'on', true);
    delete from analytics.events     where user_id = p_user;
    delete from analytics.user_daily where user_id = p_user;
    delete from analytics.users      where user_id = p_user;
    perform set_config('analytics.allow_purge', 'off', true);
end
$$;

-- Retenção: apaga eventos brutos mais velhos que p_keep. Os agregados (users, user_daily) ficam.
create or replace procedure analytics.purge_events(p_keep interval default interval '18 months')
language plpgsql as $$
declare
    v_deleted bigint;
begin
    perform set_config('analytics.allow_purge', 'on', true);
    delete from analytics.events where occurred_at < now() - p_keep;
    get diagnostics v_deleted = row_count;
    perform set_config('analytics.allow_purge', 'off', true);
    raise notice 'analytics.purge_events: % eventos apagados', v_deleted;
end
$$;
