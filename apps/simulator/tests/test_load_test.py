from __future__ import annotations

import json
from pathlib import Path
from typing import Any
from unittest.mock import AsyncMock, patch
from uuid import uuid4

import pytest
from schemas import EventCategory, EventSource, TelemetryEvent
from simulator.load_test import (
    ContainerStatSample,
    DeliveryAudit,
    EndpointStats,
    HttpLoadResult,
    LatencyStats,
    LoadTestConfig,
    MqttLoadResult,
    RateScheduler,
    WsLoadResult,
    audit_timescaledb_delivery,
    build_telemetry_event,
    build_ws_uri,
    collect_environment_info,
    compute_delivery_audit,
    compute_latency_stats,
    execute_load_test,
    generate_charts,
    main,
    parse_args,
    parse_docker_memory_mib,
    parse_docker_stats_output,
    percentile,
    render_markdown_report,
    write_report_artifacts,
)


def _clear_load_test_env(monkeypatch: pytest.MonkeyPatch) -> None:
    for var in (
        "LOAD_TEST_CLIENTS",
        "LOAD_TEST_RATE",
        "LOAD_TEST_DURATION",
        "LOAD_TEST_QOS",
        "MQTT_HOST",
        "MQTT_PORT",
        "MQTT_APP_USER",
        "MQTT_APP_PASSWORD",
        "LOAD_TEST_MQTT_TOPIC",
        "LOAD_TEST_API_URL",
        "LOAD_TEST_WS_URL",
        "LOAD_TEST_WS_TOKEN",
        "ADMIN_INITIAL_EMAIL",
        "ADMIN_INITIAL_PASSWORD",
        "DATABASE_URL",
        "POSTGRES_USER",
        "POSTGRES_PASSWORD",
        "POSTGRES_HOST",
        "POSTGRES_PORT",
        "POSTGRES_DB",
        "LOAD_TEST_OUTPUT_DIR",
    ):
        monkeypatch.delenv(var, raising=False)


def test_parse_args_defaults_env_and_validation(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _clear_load_test_env(monkeypatch)
    with patch("simulator.load_test.load_dotenv_file"):
        cfg = parse_args([])

    assert cfg.clients == 1000
    assert cfg.rate == 50.0
    assert cfg.duration == 180.0
    assert cfg.qos == 1
    assert cfg.mqtt_host == "localhost"
    assert cfg.mqtt_port == 1883
    assert cfg.mqtt_user == "app_user"
    assert cfg.mqtt_password == "app_pass_dev"
    assert cfg.mqtt_topic == "dsm/prod/app/loadtest/interacao"
    assert cfg.api_url == "http://localhost"
    assert cfg.ws_url == "ws://localhost/api/v1/ws/metrics?window=5m"
    assert cfg.admin_email == "coordenacao@fatec.sp.gov.br"
    assert cfg.admin_password == "Admin@DSM2026"
    assert cfg.ws_token is None
    assert cfg.dsn == "postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta"
    assert cfg.output_dir == Path("docs/reports")
    assert cfg.http_concurrency == 10
    assert cfg.http_interval == 0.1
    assert cfg.ws_probe_interval == 1.0
    assert cfg.connect_batch_size == 50
    assert cfg.connect_batch_delay == 0.05
    assert cfg.drain_timeout == 15.0
    assert cfg.stats_interval == 5.0
    assert cfg.containers == (
        "dsm_broker",
        "dsm_ingestor",
        "dsm_gateway",
        "dsm_db",
        "dsm_nginx",
    )

    monkeypatch.setenv("LOAD_TEST_CLIENTS", "250")
    monkeypatch.setenv("LOAD_TEST_RATE", "75.5")
    monkeypatch.setenv("LOAD_TEST_DURATION", "60")
    monkeypatch.setenv("LOAD_TEST_QOS", "2")
    monkeypatch.setenv("LOAD_TEST_WS_TOKEN", "jwt-from-env")
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:p@db:5432/custom")
    with patch("simulator.load_test.load_dotenv_file"):
        env_cfg = parse_args([])
    assert env_cfg.clients == 250
    assert env_cfg.rate == 75.5
    assert env_cfg.duration == 60.0
    assert env_cfg.qos == 2
    assert env_cfg.ws_token == "jwt-from-env"
    assert env_cfg.dsn == "postgresql://u:p@db:5432/custom"

    with patch("simulator.load_test.load_dotenv_file"):
        cli_cfg = parse_args(
            [
                "--clients",
                "100",
                "--rate",
                "20",
                "--duration",
                "10",
                "--qos",
                "0",
                "--containers",
                "dsm_broker,dsm_db",
            ]
        )
    assert cli_cfg.clients == 100
    assert cli_cfg.rate == 20.0
    assert cli_cfg.duration == 10.0
    assert cli_cfg.qos == 0
    assert cli_cfg.containers == ("dsm_broker", "dsm_db")

    for bad_argv in (
        ["--clients", "0"],
        ["--rate", "0"],
        ["--duration", "-5"],
        ["--http-concurrency", "0"],
        ["--http-interval", "-0.1"],
        ["--ws-probe-interval", "0"],
        ["--connect-batch-size", "0"],
        ["--connect-batch-delay", "-1"],
        ["--drain-timeout", "-1"],
        ["--stats-interval", "0"],
    ):
        with patch("simulator.load_test.load_dotenv_file"), pytest.raises(ValueError):
            parse_args(bad_argv)


def test_percentile_and_compute_latency_stats() -> None:
    assert percentile([], 95) == 0.0
    assert percentile([42.0], 50) == 42.0
    assert percentile([10.0, 20.0, 30.0, 40.0, 50.0], 50) == 30.0
    assert percentile([50.0, 10.0, 40.0, 20.0, 30.0], 95) == pytest.approx(48.0)

    empty = compute_latency_stats([])
    assert empty == LatencyStats(
        count=0,
        min_ms=0.0,
        p50_ms=0.0,
        p95_ms=0.0,
        p99_ms=0.0,
        max_ms=0.0,
        mean_ms=0.0,
    )

    stats = compute_latency_stats([100.0, 20.0, 50.0, 10.0, 40.0])
    assert stats.count == 5
    assert stats.min_ms == 10.0
    assert stats.p50_ms == 40.0
    assert stats.p95_ms == pytest.approx(90.0)
    assert stats.max_ms == 100.0
    assert stats.mean_ms == 44.0


def test_compute_delivery_audit() -> None:
    perfect = compute_delivery_audit(
        published_puback=9000,
        persisted_total=9000,
        persisted_distinct=9000,
    )
    assert perfect.lost_messages == 0
    assert perfect.loss_rate_pct == 0.0
    assert perfect.duplicate_messages == 0
    assert perfect.duplication_rate_pct == 0.0
    assert perfect.passed_zero_loss is True
    assert perfect.passed_zero_duplicates is True

    with_loss = compute_delivery_audit(
        published_puback=1000,
        persisted_total=980,
        persisted_distinct=980,
    )
    assert with_loss.lost_messages == 20
    assert with_loss.loss_rate_pct == pytest.approx(2.0)
    assert with_loss.passed_zero_loss is False
    assert with_loss.passed_zero_duplicates is True

    with_dups = compute_delivery_audit(
        published_puback=1000,
        persisted_total=1005,
        persisted_distinct=1000,
    )
    assert with_dups.lost_messages == 0
    assert with_dups.duplicate_messages == 5
    assert with_dups.duplication_rate_pct == pytest.approx(
        (5 / 1005) * 100.0,
        abs=1e-4,
    )
    assert with_dups.passed_zero_loss is True
    assert with_dups.passed_zero_duplicates is False

    with_pub_err = compute_delivery_audit(
        published_puback=1000,
        persisted_total=1000,
        persisted_distinct=1000,
        publish_errors=2,
    )
    assert with_pub_err.passed_zero_loss is False

    empty = compute_delivery_audit(
        published_puback=0,
        persisted_total=0,
        persisted_distinct=0,
    )
    assert empty.passed_zero_loss is False
    assert empty.passed_zero_duplicates is True


@pytest.mark.asyncio
async def test_rate_scheduler_schedule_and_async_pacing() -> None:
    scheduler = RateScheduler(rate=50.0, duration=180.0, client_count=1000)
    assert scheduler.total_messages == 9000

    items = list(scheduler.schedule())
    assert len(items) == 9000
    assert items[0] == (0, 0.0, 0)
    assert items[1] == (1, pytest.approx(0.02), 1)
    assert items[1000] == (1000, pytest.approx(20.0), 0)
    assert items[-1] == (8999, pytest.approx(8999 / 50.0), 999)

    fast = RateScheduler(rate=10.0, duration=0.4, client_count=2)
    now = [100.0]
    sleeps: list[float] = []

    def fake_clock() -> float:
        return now[0]

    async def fake_sleep(delay: float) -> None:
        sleeps.append(delay)
        now[0] += delay

    collected = [
        item
        async for item in fast.iter_scheduled(clock=fake_clock, sleep=fake_sleep)
    ]
    assert [c[0] for c in collected] == [0, 1, 2, 3]
    assert [c[2] for c in collected] == [0, 1, 0, 1]
    assert len(sleeps) == 3
    assert all(s == pytest.approx(0.1) for s in sleeps)

    with pytest.raises(ValueError):
        RateScheduler(rate=0, duration=10, client_count=1)
    with pytest.raises(ValueError):
        RateScheduler(rate=10, duration=0, client_count=1)
    with pytest.raises(ValueError):
        RateScheduler(rate=10, duration=10, client_count=0)


def test_parse_docker_memory_mib_and_stats_output() -> None:
    assert parse_docker_memory_mib("512MiB") == pytest.approx(512.0)
    assert parse_docker_memory_mib("1.5GiB / 2GiB") == pytest.approx(1536.0)
    assert parse_docker_memory_mib("2048KiB") == pytest.approx(2.0)
    assert parse_docker_memory_mib("1048576B") == pytest.approx(1.0)
    assert parse_docker_memory_mib("100MB") == pytest.approx(
        100_000_000 / (1024 * 1024)
    )
    assert parse_docker_memory_mib("1GB") == pytest.approx(
        1_000_000_000 / (1024 * 1024)
    )
    assert parse_docker_memory_mib("500kB") == pytest.approx(
        500_000 / (1024 * 1024)
    )

    with pytest.raises(ValueError):
        parse_docker_memory_mib("not-a-size")

    stdout = (
        "dsm_broker\t12.34%\t45.5MiB / 256MiB\n"
        "/dsm_ingestor\t33.10%\t0.25GiB / 512MiB\n"
        "other_container\t99.9%\t1GiB / 2GiB\n"
        "dsm_db\tinvalid%\t10MiB / 256MiB\n"
        "dsm_gateway\t8.50%\t128MiB / 512MiB"
    )
    samples = parse_docker_stats_output(
        stdout,
        containers=("dsm_broker", "dsm_ingestor", "dsm_gateway", "dsm_db"),
        elapsed_s=15.0,
    )
    assert len(samples) == 3
    assert samples[0] == ContainerStatSample(
        elapsed_s=15.0,
        container="dsm_broker",
        cpu_pct=12.34,
        mem_mib=45.5,
    )
    assert samples[1].container == "dsm_ingestor"
    assert samples[1].mem_mib == pytest.approx(256.0)
    assert samples[2].container == "dsm_gateway"


def test_build_telemetry_event_regular_and_probe() -> None:
    session_id = str(uuid4())
    run_id = "run-1234"
    seen_sources: set[EventSource] = set()

    for seq in range(6):
        event_id, raw_json = build_telemetry_event(
            session_id=session_id,
            run_id=run_id,
            seq=seq,
        )
        parsed = json.loads(raw_json)
        assert parsed["schema_version"] == "1.0"
        model = TelemetryEvent.model_validate(parsed)
        assert model.event_id == event_id
        assert model.session_id == session_id
        assert model.category == EventCategory.INTERACAO_TELA
        assert model.payload["load_test_run_id"] == run_id
        assert "screen_name" in model.payload
        seen_sources.add(model.source)

    assert seen_sources == {
        EventSource.APP_MOBILE,
        EventSource.APP_WEB,
        EventSource.APP_DESKTOP,
    }

    probe_ref = str(uuid4())
    probe_event_id, probe_raw = build_telemetry_event(
        session_id=session_id,
        run_id=run_id,
        seq=99,
        probe_ref=probe_ref,
    )
    probe_model = TelemetryEvent.model_validate_json(probe_raw)
    assert probe_model.event_id == probe_event_id
    assert probe_model.schema_version == "1.0"
    assert probe_model.category == EventCategory.PRESENCA_EVENTO
    assert probe_model.payload["event_id"] == probe_ref
    assert probe_model.payload["load_test_run_id"] == run_id


def test_build_ws_uri_preserves_query_params() -> None:
    assert (
        build_ws_uri("ws://localhost/api/v1/ws/metrics?window=5m", "tok123")
        == "ws://localhost/api/v1/ws/metrics?window=5m&token=tok123"
    )
    assert (
        build_ws_uri("ws://localhost/api/v1/ws/metrics", "tok123")
        == "ws://localhost/api/v1/ws/metrics?token=tok123"
    )
    assert (
        build_ws_uri("ws://localhost/api/v1/ws/metrics?window=5m", None)
        == "ws://localhost/api/v1/ws/metrics?window=5m"
    )


def test_collect_environment_info() -> None:
    info = collect_environment_info()
    for key in (
        "os",
        "python_version",
        "cpu_count",
        "memory_total_mib",
        "hostname",
        "topology",
    ):
        assert key in info
    assert info["cpu_count"] >= 1


def _sample_report_data(*, overall_passed: bool = True) -> dict[str, Any]:
    return {
        "run_id": "test-run-001",
        "generated_at": "2026-12-06T20:00:00+00:00",
        "environment": {
            "os": "Linux 6.x",
            "python_version": "3.12.0",
            "cpu_count": 8,
            "memory_total_mib": 16384.0,
            "hostname": "dev-host",
            "topology": "Docker Compose local (Nginx + Gateway + Ingestor + Mosquitto + TimescaleDB)",
        },
        "config": {
            "clients": 1000,
            "rate": 50.0,
            "duration": 180.0,
            "qos": 1,
            "mqtt_host": "localhost",
            "mqtt_port": 1883,
            "mqtt_topic": "dsm/prod/app/loadtest/interacao",
            "api_url": "http://localhost",
            "ws_url": "ws://localhost/api/v1/ws/metrics?window=5m",
            "http_concurrency": 10,
            "ws_probe_interval": 1.0,
        },
        "sla": {
            "rnf04_passed": overall_passed,
            "rnf05_passed": True,
            "rnf06_passed": True,
            "rnf07_passed": True,
            "overall_passed": overall_passed,
        },
        "mqtt": {
            "target_clients": 1000,
            "peak_connected_clients": 1000,
            "connection_errors": 0,
            "ramp_up_seconds": 2.4,
            "actual_duration_seconds": 179.98,
            "target_rate_msg_per_sec": 50.0,
            "sustained_rate_msg_per_sec": 50.01,
            "published_puback": 9000,
            "publish_errors": 0,
            "drain_seconds": 1.2,
            "published_per_second": [{"second": i, "count": 50} for i in range(5)],
            "ingested_per_second": [{"second": i, "count": 50} for i in range(5)],
        },
        "delivery_audit": {
            "published_puback": 9000,
            "persisted_total": 9000,
            "persisted_distinct": 9000,
            "publish_errors": 0,
            "lost_messages": 0,
            "loss_rate_pct": 0.0,
            "duplicate_messages": 0,
            "duplication_rate_pct": 0.0,
            "passed_zero_loss": True,
            "passed_zero_duplicates": True,
        },
        "http": {
            "total_requests": 300,
            "error_count": 0,
            "concurrency": 10,
            "stats_ms": {
                "count": 300,
                "min_ms": 5.0,
                "p50_ms": 22.0,
                "p95_ms": 48.0 if overall_passed else 750.0,
                "p99_ms": 62.0,
                "max_ms": 80.0,
                "mean_ms": 25.0,
            },
            "per_endpoint": {
                "/api/v1/course": {
                    "endpoint": "/api/v1/course",
                    "requests": 100,
                    "error_count": 0,
                    "status_counts": {"200": 100},
                    "stats_ms": {
                        "count": 100,
                        "min_ms": 5.0,
                        "p50_ms": 20.0,
                        "p95_ms": 40.0,
                        "p99_ms": 55.0,
                        "max_ms": 70.0,
                        "mean_ms": 22.0,
                    },
                }
            },
            "series": [
                {"elapsed_s": 1.0, "latency_ms": 20.0},
                {"elapsed_s": 2.0, "latency_ms": 35.0},
            ],
        },
        "websocket": {
            "probes_sent": 5,
            "probes_received": 5,
            "stats_ms": {
                "count": 5,
                "min_ms": 40.0,
                "p50_ms": 95.0,
                "p95_ms": 180.0,
                "p99_ms": 195.0,
                "max_ms": 200.0,
                "mean_ms": 110.0,
            },
            "series": [
                {"elapsed_s": 1.0, "latency_ms": 95.0},
                {"elapsed_s": 2.0, "latency_ms": 180.0},
            ],
        },
        "resources": {
            "samples": [
                {
                    "elapsed_s": 0.0,
                    "container": "dsm_broker",
                    "cpu_pct": 12.0,
                    "mem_mib": 40.0,
                },
                {
                    "elapsed_s": 5.0,
                    "container": "dsm_broker",
                    "cpu_pct": 18.0,
                    "mem_mib": 44.0,
                },
                {
                    "elapsed_s": 5.0,
                    "container": "dsm_db",
                    "cpu_pct": 25.0,
                    "mem_mib": 150.0,
                },
            ],
            "summary": {
                "dsm_broker": {
                    "samples": 2,
                    "cpu_avg_pct": 15.0,
                    "cpu_peak_pct": 18.0,
                    "mem_avg_mib": 42.0,
                    "mem_peak_mib": 44.0,
                },
                "dsm_db": {
                    "samples": 1,
                    "cpu_avg_pct": 25.0,
                    "cpu_peak_pct": 25.0,
                    "mem_avg_mib": 150.0,
                    "mem_peak_mib": 150.0,
                },
            },
        },
        "tuning_notes": "Aumentado max_connections no Mosquitto para 2048.",
    }


def test_generate_charts_render_markdown_and_write_artifacts(tmp_path: Path) -> None:
    report = _sample_report_data(overall_passed=True)
    json_path, md_path, charts = write_report_artifacts(report, tmp_path)

    assert json_path == tmp_path / "load_test_report.json"
    assert md_path == tmp_path / "load_test_report.md"
    assert json_path.is_file()
    assert md_path.is_file()
    assert set(charts.keys()) == {"latency", "throughput", "resources"}

    for filename in charts.values():
        png = tmp_path / filename
        assert png.is_file()
        assert png.read_bytes().startswith(b"\x89PNG")

    md = md_path.read_text(encoding="utf-8")
    for token in (
        "RNF04",
        "RNF05",
        "RNF06",
        "RNF07",
        "APROVADO",
        "load_test_latency.png",
        "load_test_throughput.png",
        "load_test_resources.png",
        "/api/v1/course",
        "dsm_broker",
        "Aumentado max_connections no Mosquitto para 2048.",
    ):
        assert token in md

    failed_md = render_markdown_report(
        _sample_report_data(overall_passed=False),
        charts,
    )
    assert "REPROVADO" in failed_md

    empty_dir = tmp_path / "empty_charts"
    empty_report = _sample_report_data()
    empty_report["http"]["series"] = []
    empty_report["websocket"]["series"] = []
    empty_report["mqtt"]["published_per_second"] = []
    empty_report["mqtt"]["ingested_per_second"] = []
    empty_report["resources"]["samples"] = []
    empty_charts = generate_charts(empty_report, empty_dir)
    for filename in empty_charts.values():
        assert (empty_dir / filename).is_file()


@pytest.mark.asyncio
async def test_audit_timescaledb_delivery_polls_and_handles_empty() -> None:
    empty_audit, empty_buckets, drain_s = await audit_timescaledb_delivery(
        dsn="postgresql://u:p@localhost:5432/db",
        event_ids=[],
        start_epoch=1000.0,
        drain_timeout=1.0,
    )
    assert empty_audit.published_puback == 0
    assert empty_buckets == []
    assert drain_s == 0.0

    mock_conn = AsyncMock()
    mock_conn.fetchrow.side_effect = [
        {"total": 2, "distinct_count": 2},
        {"total": 3, "distinct_count": 3},
    ]
    mock_conn.fetch.return_value = [
        {"sec": 0, "cnt": 2},
        {"sec": 1, "cnt": 1},
    ]
    mock_conn.close = AsyncMock()

    with patch(
        "simulator.load_test.asyncpg.connect",
        new=AsyncMock(return_value=mock_conn),
    ):
        audit, buckets, _ = await audit_timescaledb_delivery(
            dsn="postgresql://u:p@localhost:5432/db",
            event_ids=[str(uuid4()), str(uuid4()), str(uuid4())],
            start_epoch=1000.0,
            drain_timeout=5.0,
            poll_interval=0.01,
        )

    assert audit == DeliveryAudit(
        published_puback=3,
        persisted_total=3,
        persisted_distinct=3,
        publish_errors=0,
        lost_messages=0,
        loss_rate_pct=0.0,
        duplicate_messages=0,
        duplication_rate_pct=0.0,
        passed_zero_loss=True,
        passed_zero_duplicates=True,
    )
    assert buckets == [{"second": 0, "count": 2}, {"second": 1, "count": 1}]
    mock_conn.close.assert_awaited_once()


@pytest.mark.asyncio
async def test_execute_load_test_and_main_exit_codes(tmp_path: Path) -> None:
    cfg = LoadTestConfig(
        clients=10,
        rate=50.0,
        duration=2.0,
        qos=1,
        mqtt_host="localhost",
        mqtt_port=1883,
        mqtt_user="app_user",
        mqtt_password="app_pass_dev",
        mqtt_topic="dsm/prod/app/loadtest/interacao",
        api_url="http://localhost",
        ws_url="ws://localhost/api/v1/ws/metrics?window=5m",
        admin_email="coordenacao@fatec.sp.gov.br",
        admin_password="Admin@DSM2026",
        ws_token="fake-jwt",
        dsn="postgresql://u:p@localhost:5432/db",
        output_dir=tmp_path,
        http_concurrency=2,
        http_interval=0.05,
        ws_probe_interval=0.5,
        connect_batch_size=5,
        connect_batch_delay=0.0,
        drain_timeout=1.0,
        stats_interval=0.5,
        containers=("dsm_broker",),
        notes_file=None,
    )

    mqtt_ok = MqttLoadResult(
        peak_connected_clients=10,
        connection_errors=0,
        ramp_up_seconds=0.1,
        actual_duration_seconds=2.0,
        published_event_ids=[str(uuid4()) for _ in range(100)],
        publish_errors=0,
        published_per_second=[{"second": 0, "count": 50}, {"second": 1, "count": 50}],
        start_wall_epoch=1700000000.0,
    )
    http_ok = HttpLoadResult(
        total_requests=20,
        error_count=0,
        concurrency=2,
        stats=compute_latency_stats([25.0] * 20),
        per_endpoint={
            "/api/v1/course": EndpointStats(
                endpoint="/api/v1/course",
                requests=20,
                error_count=0,
                status_counts={200: 20},
                stats=compute_latency_stats([25.0] * 20),
            )
        },
        series=[{"elapsed_s": 0.5, "latency_ms": 25.0}],
    )
    ws_ok = WsLoadResult(
        probes_sent=2,
        probes_received=2,
        stats=compute_latency_stats([80.0, 120.0]),
        series=[{"elapsed_s": 0.5, "latency_ms": 80.0}],
    )
    audit_ok = compute_delivery_audit(100, 100, 100)
    samples = [ContainerStatSample(0.5, "dsm_broker", 10.0, 40.0)]

    async def fake_run_phase(
        _cfg: LoadTestConfig,
        _run_id: str,
        _token: str | None,
    ) -> tuple[MqttLoadResult, HttpLoadResult, WsLoadResult, list[ContainerStatSample]]:
        return mqtt_ok, http_ok, ws_ok, samples

    async def fake_audit_ok(
        **_kwargs: Any,
    ) -> tuple[DeliveryAudit, list[dict[str, int]], float]:
        return audit_ok, [{"second": 0, "count": 50}, {"second": 1, "count": 50}], 0.2

    code_ok = await execute_load_test(
        cfg,
        resolve_token_fn=AsyncMock(return_value="fake-jwt"),
        run_load_phase_fn=fake_run_phase,
        audit_db_fn=fake_audit_ok,
    )
    assert code_ok == 0
    report_json = json.loads((tmp_path / "load_test_report.json").read_text("utf-8"))
    assert report_json["sla"]["overall_passed"] is True

    async def fake_audit_loss(
        **_kwargs: Any,
    ) -> tuple[DeliveryAudit, list[dict[str, int]], float]:
        return compute_delivery_audit(100, 95, 95), [], 1.0

    code_fail = await execute_load_test(
        cfg,
        resolve_token_fn=AsyncMock(return_value="fake-jwt"),
        run_load_phase_fn=fake_run_phase,
        audit_db_fn=fake_audit_loss,
    )
    assert code_fail == 1
    assert main(["--clients", "0"]) == 2


@pytest.mark.asyncio
async def test_resolve_ws_token_and_notes_file(tmp_path: Path) -> None:
    from simulator.load_test import _read_tuning_notes, resolve_ws_token

    notes_md = tmp_path / "notes.md"
    notes_md.write_text("- Ajuste 1: max_connections=2048", encoding="utf-8")
    assert _read_tuning_notes(notes_md) == "- Ajuste 1: max_connections=2048"

    notes_json = tmp_path / "notes.json"
    notes_json.write_text(
        json.dumps({"tuning_notes": "Pool asyncpg ajustado para 20 conexões"}),
        encoding="utf-8",
    )
    assert _read_tuning_notes(notes_json) == "Pool asyncpg ajustado para 20 conexões"

    base_kwargs: dict[str, Any] = {
        "clients": 10,
        "rate": 50.0,
        "duration": 1.0,
        "qos": 1,
        "mqtt_host": "localhost",
        "mqtt_port": 1883,
        "mqtt_user": "app_user",
        "mqtt_password": "app_pass_dev",
        "mqtt_topic": "dsm/prod/app/loadtest/interacao",
        "api_url": "http://localhost",
        "ws_url": "ws://localhost/api/v1/ws/metrics?window=5m",
        "admin_email": "coordenacao@fatec.sp.gov.br",
        "admin_password": "Admin@DSM2026",
        "ws_token": "explicit-token",
        "dsn": "postgresql://u:p@localhost:5432/db",
        "output_dir": tmp_path,
        "http_concurrency": 2,
        "http_interval": 0.05,
        "ws_probe_interval": 1.0,
        "connect_batch_size": 5,
        "connect_batch_delay": 0.0,
        "drain_timeout": 1.0,
        "stats_interval": 1.0,
        "containers": ("dsm_broker",),
        "notes_file": None,
    }
    assert await resolve_ws_token(LoadTestConfig(**base_kwargs)) == "explicit-token"

    public_ws_cfg = LoadTestConfig(
        **{**base_kwargs, "ws_token": None, "ws_url": "ws://localhost/ws/public"}
    )
    assert await resolve_ws_token(public_ws_cfg) is None


@pytest.mark.asyncio
async def test_ws_probe_listener_correlates_event_checkins() -> None:
    import asyncio
    import time
    from contextlib import asynccontextmanager

    from simulator.load_test import _ws_probe_listener

    probe_ref = str(uuid4())
    frames = [
        json.dumps({"type": "snapshot", "data": {"event_checkins": {}}}),
        json.dumps(
            {
                "type": "metrics_update",
                "data": {"event_checkins": {probe_ref: 1}},
            }
        ),
    ]

    class FakeWs:
        def __init__(self) -> None:
            self._idx = 0

        async def recv(self) -> str:
            if self._idx < len(frames):
                frame = frames[self._idx]
                self._idx += 1
                return frame
            await asyncio.sleep(0.05)
            raise TimeoutError

    @asynccontextmanager
    async def fake_connect(*_args: Any, **_kwargs: Any):
        yield FakeWs()

    pending_probes = {probe_ref: (time.monotonic() - 0.05, 1.0)}
    ready = asyncio.Event()
    stop = asyncio.Event()
    stop.set()

    with patch("simulator.load_test.websockets.connect", side_effect=fake_connect):
        samples = await _ws_probe_listener(
            "ws://localhost/api/v1/ws/metrics?window=5m&token=abc",
            pending_probes,
            ready,
            stop,
            ws_drain_seconds=1.0,
        )

    assert ready.is_set()
    assert not pending_probes
    assert len(samples) == 1
    assert samples[0]["elapsed_s"] == 1.0
    assert samples[0]["latency_ms"] >= 40.0
