import json
import random
from datetime import UTC, datetime, timedelta
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest
from schemas import EventCategory, EventSource, TelemetryEvent
from simulator.benchmark import (
    QueryStats,
    build_dsn,
    build_queries,
    create_session_pool,
    generate_charts,
    generate_event_row,
    load_dotenv_file,
    parse_args,
    percentile,
    render_report,
    run_benchmark,
)


def test_build_dsn_defaults_and_override(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("DATABASE_URL", raising=False)
    monkeypatch.delenv("POSTGRES_USER", raising=False)
    monkeypatch.delenv("POSTGRES_PASSWORD", raising=False)
    monkeypatch.delenv("POSTGRES_HOST", raising=False)
    monkeypatch.delenv("POSTGRES_PORT", raising=False)
    monkeypatch.delenv("POSTGRES_DB", raising=False)

    assert build_dsn() == "postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta"

    monkeypatch.setenv("POSTGRES_USER", "custom_u")
    monkeypatch.setenv("POSTGRES_DB", "custom_db")
    assert build_dsn() == "postgresql://custom_u:dsm_password@localhost:5432/custom_db"

    monkeypatch.setenv("DATABASE_URL", "postgresql://explicit:pass@db:5432/prod")
    assert build_dsn() == "postgresql://explicit:pass@db:5432/prod"


def test_load_dotenv_file(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("POSTGRES_USER", raising=False)
    monkeypatch.setenv("POSTGRES_DB", "already_set")

    env_file = tmp_path / ".env"
    env_file.write_text(
        '# Comentario\nPOSTGRES_USER="env_user"\nPOSTGRES_DB=ignored_db\nINVALID_LINE\n',
        encoding="utf-8",
    )

    load_dotenv_file(env_file)
    assert build_dsn() == "postgresql://env_user:dsm_password@localhost:5432/already_set"


def test_parse_args_and_validation(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:p@localhost:5432/db")
    cfg = parse_args(
        [
            "--rows",
            "500",
            "--batch-size",
            "100",
            "--iterations",
            "5",
            "--seed",
            "99",
            "--clear",
        ]
    )
    assert cfg.rows == 500
    assert cfg.batch_size == 100
    assert cfg.iterations == 5
    assert cfg.seed == 99
    assert cfg.clear is True

    with pytest.raises(ValueError):
        parse_args(["--rows", "0"])
    with pytest.raises(ValueError):
        parse_args(["--batch-size", "-10"])
    with pytest.raises(ValueError):
        parse_args(["--iterations", "0"])


def test_generate_event_row_matches_telemetry_schema() -> None:
    rng = random.Random(123)
    now = datetime(2026, 12, 1, 12, 0, 0, tzinfo=UTC)
    sessions = create_session_pool(rng, count=10)

    assert len(sessions) == 10

    for _ in range(50):
        event_id, ts, session_id, source, category, payload_raw = generate_event_row(
            rng, now, sessions
        )
        assert session_id in sessions
        assert now - timedelta(days=30) <= ts <= now

        payload = json.loads(payload_raw)
        event = TelemetryEvent(
            timestamp=ts,
            event_id=event_id,
            session_id=session_id,
            source=EventSource(source),
            category=EventCategory(category),
            payload=payload,
        )
        assert event.schema_version == "1.0"


def test_percentile_calculation() -> None:
    assert percentile([], 95) == 0.0
    assert percentile([10.0], 50) == 10.0
    values = [10.0, 20.0, 30.0, 40.0, 50.0]
    assert percentile(values, 50) == 30.0
    assert percentile(values, 95) == pytest.approx(48.0)


def test_build_queries_contains_expected_analytical_cases() -> None:
    now = datetime(2026, 12, 1, 12, 0, 0, tzinfo=UTC)
    queries = build_queries(now)
    names = [q[0] for q in queries]
    assert names == [
        "Q1_janela_temporal_7d",
        "Q2_ranking_telas_25d",
        "Q3_sessoes_unicas_7d",
    ]
    for _, _, sql in queries:
        formatted = sql.format(table="telemetry_events")
        assert "{table}" not in formatted
        assert "telemetry_events" in formatted


def test_generate_charts_and_render_report(tmp_path: Path) -> None:
    sample_stats = [
        QueryStats(
            name="Q1_janela_temporal_7d",
            description="Teste Q1",
            hypertable_latencies_ms=[12.0, 15.0],
            control_latencies_ms=[450.0, 500.0],
            hypertable_p50_ms=13.5,
            hypertable_p95_ms=14.8,
            hypertable_p99_ms=15.0,
            control_p50_ms=475.0,
            control_p95_ms=497.5,
            control_p99_ms=500.0,
            hypertable_cpu_pct=12.5,
            control_cpu_pct=68.0,
        ),
        QueryStats(
            name="Q2_ranking_telas_25d",
            description="Teste Q2",
            hypertable_latencies_ms=[22.0, 25.0],
            control_latencies_ms=[650.0, 700.0],
            hypertable_p50_ms=23.5,
            hypertable_p95_ms=24.8,
            hypertable_p99_ms=25.0,
            control_p50_ms=675.0,
            control_p95_ms=697.5,
            control_p99_ms=700.0,
            hypertable_cpu_pct=18.0,
            control_cpu_pct=74.0,
        ),
    ]
    disk = {
        "hypertable_total_bytes": 40 * 1024 * 1024,
        "hypertable_table_bytes": 25 * 1024 * 1024,
        "hypertable_index_bytes": 15 * 1024 * 1024,
        "control_total_bytes": 120 * 1024 * 1024,
        "control_table_bytes": 80 * 1024 * 1024,
        "control_index_bytes": 40 * 1024 * 1024,
    }
    plans = {
        "timestamp_desc_category": "Index Scan using idx_telemetry_events_timestamp_category",
        "category_timestamp_desc": "Index Scan using idx_bench_category_timestamp",
    }

    latency_png, disk_png = generate_charts(sample_stats, disk, tmp_path)
    assert latency_png.is_file()
    assert disk_png.is_file()

    cfg = parse_args(["--rows", "1000", "--iterations", "2"])
    md = render_report(cfg, 1.2, 2.5, sample_stats, disk, plans)
    assert "APROVADO" in md
    assert "Q1_janela_temporal_7d" in md
    assert "Q2_ranking_telas_25d" in md
    assert "14 dias" in md
    assert md.count("## 2.") == 1
    assert md.count("## 3.") == 1
    assert md.count("## 4.") == 1
    assert md.count("```text") == 2
    assert "latencia_comparativa.png" in md
    assert "armazenamento_comparativo.png" in md



def test_run_benchmark_end_to_end_mocked(tmp_path: Path) -> None:
    cfg = parse_args(
        [
            "--rows",
            "10",
            "--batch-size",
            "5",
            "--iterations",
            "2",
            "--output-dir",
            str(tmp_path),
        ]
    )

    mock_cursor = MagicMock()
    mock_cursor.fetchone.side_effect = [
        (50_000_000, 30_000_000, 20_000_000),
        (150_000_000, 100_000_000, 50_000_000),
    ]
    mock_cursor.fetchall.return_value = [("Seq Scan on telemetry_events",)]

    mock_conn = MagicMock()
    mock_conn.__enter__.return_value = mock_conn
    mock_conn.cursor.return_value.__enter__.return_value = mock_cursor

    with (
        patch("simulator.benchmark.psycopg.connect", return_value=mock_conn),
        patch("simulator.benchmark.sample_container_cpu", return_value=15.0),
    ):
        exit_code = run_benchmark(cfg)

    assert exit_code == 0
    assert (tmp_path / "relatorio_benchmark_iteracao3.md").is_file()
    assert (tmp_path / "latencia_comparativa.png").is_file()
    assert (tmp_path / "armazenamento_comparativo.png").is_file()
