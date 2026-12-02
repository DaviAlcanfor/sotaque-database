# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["pgserver>=0.1.4", "psycopg[binary]>=3.2"]
# ///
"""Sobe um Postgres temporário, aplica sql/, roda os testes, carrega o seed fictício e confere as views.

Uso:
    uv run scripts/check.py                  # testa tudo
    uv run scripts/check.py --export bi.json # também grava os dados das views (para o BI)

Ou aponte para um banco existente com DATABASE_URL (cuidado: carrega dados fictícios nele).
"""

import json
import os
import sys
import tempfile
from datetime import date
from decimal import Decimal
from pathlib import Path

import psycopg

ROOT = Path(__file__).resolve().parent.parent
VIEWS = [
    "v_daily_activity", "v_active_users", "v_language_mix", "v_channel_mix",
    "v_top_mistakes", "v_level_distribution", "v_onboarding_funnel", "v_streaks", "mv_kpis",
]


def run_file(conn: psycopg.Connection, path: Path) -> None:
    conn.execute(path.read_text(encoding="utf8"))  # type: ignore[arg-type]  # arquivo nosso, várias instruções
    print("ok", path.relative_to(ROOT).as_posix())


def rows(conn: psycopg.Connection, view: str) -> list[dict[str, object]]:
    cur = conn.execute(f"select * from analytics.{view}")
    names = [c.name for c in cur.description or []]
    return [dict(zip(names, r, strict=True)) for r in cur.fetchall()]


def plain(value: object) -> object:
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, date):
        return value.isoformat()
    return value


def main() -> None:
    url = os.environ.get("DATABASE_URL")
    if not url:
        import pgserver  # só quando não há banco: Postgres embutido, sem instalar nada

        url = pgserver.get_server(tempfile.mkdtemp(), cleanup_mode="stop").get_uri()

    with psycopg.connect(url, autocommit=True) as conn:
        for path in sorted((ROOT / "sql").glob("*.sql")):
            run_file(conn, path)
        run_file(conn, ROOT / "tests" / "checks.sql")
        run_file(conn, ROOT / "seeds" / "fake_events.sql")

        data = {view: [{k: plain(v) for k, v in r.items()} for r in rows(conn, view)] for view in VIEWS}
        for view, result in data.items():
            assert result, f"analytics.{view} veio vazia"
        kpis = data["mv_kpis"][0]
        for key in ("d1_pct", "d7_pct", "d30_pct", "audio_pct_7d", "card_accuracy_pct_7d"):
            assert 0 <= float(kpis[key]) <= 100, f"{key} fora de 0–100: {kpis[key]}"  # type: ignore[arg-type]

        for path in sorted((ROOT / "queries").glob("*.sql")):
            assert conn.execute(path.read_text(encoding="utf8")).fetchall(), f"{path.name} veio vazia"  # type: ignore[arg-type]
            print("ok", path.relative_to(ROOT).as_posix())

        count = "select count(*) from analytics.events"
        before = conn.execute(count).fetchone()
        for path in sorted((ROOT / "sql").glob("*.sql")):
            conn.execute(path.read_text(encoding="utf8"))  # type: ignore[arg-type]
        assert conn.execute(count).fetchone() == before, "reaplicar sql/ mudou os eventos"
        conn.execute("call analytics.refresh_kpis()")
        print("ok sql/ reaplicado sem perder dados")

        print(f"\n{before[0] if before else 0} eventos fictícios")
        print(json.dumps(kpis, ensure_ascii=False, indent=2))

    if "--export" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--export") + 1])
        out.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf8")
        print("dados das views em", out)


if __name__ == "__main__":
    main()
