from __future__ import annotations

import asyncio
import importlib.util
import json
import logging
import sys
import time
import tomllib
from contextlib import asynccontextmanager
from pathlib import Path

import httpx
import pytest

REPO_ROOT = Path(__file__).resolve().parents[3]
SCRIPT_PATH = REPO_ROOT / "apps" / "gateway" / "scripts" / "measure_latency.py"
MAKEFILE_PATH = REPO_ROOT / "Makefile"
GATEWAY_PYPROJECT_PATH = REPO_ROOT / "apps" / "gateway" / "pyproject.toml"


def _load_script_module():
    spec = importlib.util.spec_from_file_location("measure_latency", SCRIPT_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules["measure_latency"] = module
    spec.loader.exec_module(module)
    return module


def test_makefile_defines_benchmark_latency_target():
    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    assert "benchmark-latency" in makefile
    assert "apps/gateway/scripts/measure_latency.py" in makefile


def test_compute_stats_and_thresholds():
    mod = _load_script_module()

    values = [float(i) for i in range(1, 101)]
    stats = mod.compute_latency_stats(values)
    assert stats.count == 100
    assert stats.min_ms == 1.0
    assert stats.max_ms == 100.0
    assert 49.0 <= stats.p50_ms <= 52.0
    assert 94.0 <= stats.p95_ms <= 96.0
    assert 98.0 <= stats.p99_ms <= 100.0

    assert mod.check_rnf05(stats, expected_events=100) is True
    assert mod.check_rnf05(stats, expected_events=101) is False
    assert mod.check_rnf04(stats, error_count=0) is True
    assert mod.check_rnf04(stats, error_count=1) is False

    slow_rnf04 = mod.compute_latency_stats([600.0] * 100)
    assert mod.check_rnf04(slow_rnf04, error_count=0) is False

    slow_rnf05 = mod.compute_latency_stats([100.0] * 99 + [3500.0])
    assert mod.check_rnf05(slow_rnf05, expected_events=100) is False


async def test_run_benchmark_generates_json_and_markdown_reports(tmp_path: Path):
    mod = _load_script_module()

    async def fake_login(cfg):
        return "fake-jwt-token"

    async def fake_ws_mqtt(cfg, token: str):
        assert token == "fake-jwt-token"
        return mod.WsMqttResult(
            expected_events=cfg.events,
            received_events=cfg.events,
            latencies_ms=[45.0 + (i % 10) for i in range(cfg.events)],
            stats=mod.compute_latency_stats([45.0 + (i % 10) for i in range(cfg.events)]),
            passed=True,
        )

    async def fake_http(cfg, token: str):
        assert token == "fake-jwt-token"
        latencies = [12.0 + (i % 5) for i in range(cfg.http_requests)]
        per_endpoint = {
            ep: mod.EndpointHttpStats(
                endpoint=ep,
                requests=cfg.http_requests // len(cfg.endpoints),
                status_counts={200: cfg.http_requests // len(cfg.endpoints)},
                error_count=0,
                stats=mod.compute_latency_stats([12.0, 15.0]),
            )
            for ep in cfg.endpoints
        }
        return mod.HttpBenchmarkResult(
            total_requests=cfg.http_requests,
            concurrency=cfg.concurrency,
            error_count=0,
            latencies_ms=latencies,
            stats=mod.compute_latency_stats(latencies),
            per_endpoint=per_endpoint,
            passed=True,
        )

    cfg = mod.BenchmarkConfig(
        base_url="http://127.0.0.1:80",
        ws_url="ws://127.0.0.1:80",
        email="coordenacao@fatec.sp.gov.br",
        password="Admin@DSM2026",
        mqtt_host="127.0.0.1",
        mqtt_port=1883,
        mqtt_user="simulator_user",
        mqtt_password="simulator_pass_dev",
        mqtt_topic="dsm/prod/totem/presenca/evento",
        events=100,
        interval_ms=50.0,
        http_requests=200,
        concurrency=20,
        endpoints=(
            "/api/v1/course",
            "/api/v1/projects",
            "/api/v1/admin/metrics/realtime",
        ),
        output_dir=tmp_path,
        ws_timeout=15.0,
    )

    exit_code = await mod.execute_benchmark(
        cfg,
        login_fn=fake_login,
        ws_mqtt_fn=fake_ws_mqtt,
        http_fn=fake_http,
    )
    assert exit_code == 0

    json_path = tmp_path / "latency_benchmark_report.json"
    md_path = tmp_path / "latency_benchmark_report.md"
    assert json_path.exists()
    assert md_path.exists()

    report_json = json.loads(json_path.read_text(encoding="utf-8"))
    assert report_json["rnf05"]["passed"] is True
    assert report_json["rnf05"]["expected_events"] == 100
    assert report_json["rnf05"]["received_events"] == 100
    assert report_json["rnf04"]["passed"] is True
    assert report_json["rnf04"]["total_requests"] == 200
    assert report_json["rnf04"]["concurrency"] == 20

    report_md = md_path.read_text(encoding="utf-8")
    assert "RNF05" in report_md
    assert "RNF04" in report_md
    assert "/api/v1/course" in report_md
    assert "/api/v1/projects" in report_md
    assert "/api/v1/admin/metrics/realtime" in report_md


@pytest.mark.parametrize(
    ("base_url", "expected_ws"),
    [
        ("http://127.0.0.1:80", "ws://127.0.0.1:80"),
        ("https://dsm.example.com/", "wss://dsm.example.com"),
    ],
)
def test_derive_ws_url(base_url: str, expected_ws: str):
    mod = _load_script_module()
    assert mod.derive_ws_url(base_url) == expected_ws


def test_gateway_pyproject_declares_websockets_explicitly():
    data = tomllib.loads(GATEWAY_PYPROJECT_PATH.read_text(encoding="utf-8"))
    dev_deps = data.get("dependency-groups", {}).get("dev", [])
    runtime_deps = data.get("project", {}).get("dependencies", [])
    all_deps = [*runtime_deps, *dev_deps]
    assert any(dep.lower().startswith("websockets") for dep in all_deps)


async def test_measure_ws_mqtt_latency_fails_immediately_when_receiver_crashes(
    monkeypatch: pytest.MonkeyPatch,
):
    mod = _load_script_module()

    class BrokenWS:
        def __init__(self) -> None:
            self.calls = 0

        async def recv(self) -> str:
            self.calls += 1
            if self.calls == 1:
                return json.dumps({"type": "snapshot", "data": {"event_checkins": {}}})
            await asyncio.sleep(0.02)
            raise RuntimeError("ws receiver crashed")

    @asynccontextmanager
    async def fake_ws_connect(*_args, **_kwargs):
        yield BrokenWS()

    class FakeMqtt:
        async def publish(self, *_args, **_kwargs) -> None:
            return None

    @asynccontextmanager
    async def fake_mqtt_client(*_args, **_kwargs):
        yield FakeMqtt()

    monkeypatch.setattr(mod.websockets, "connect", fake_ws_connect)
    monkeypatch.setattr(mod.aiomqtt, "Client", fake_mqtt_client)

    cfg = mod.BenchmarkConfig(
        base_url="http://127.0.0.1:80",
        ws_url="ws://127.0.0.1:80",
        email="coordenacao@fatec.sp.gov.br",
        password="Admin@DSM2026",
        mqtt_host="127.0.0.1",
        mqtt_port=1883,
        mqtt_user="simulator_user",
        mqtt_password="simulator_pass_dev",
        mqtt_topic="dsm/prod/totem/presenca/evento",
        events=5,
        interval_ms=0.0,
        http_requests=1,
        concurrency=1,
        endpoints=("/api/v1/admin/metrics/realtime",),
        output_dir=Path("docs/reports"),
        ws_timeout=10.0,
    )

    t0 = time.perf_counter()
    with pytest.raises(RuntimeError, match="ws receiver crashed"):
        await mod.measure_ws_mqtt_latency(cfg, "jwt-token")
    elapsed = time.perf_counter() - t0
    assert elapsed < 2.0


async def test_measure_http_latency_logs_warning_when_course_cleanup_not_204(
    monkeypatch: pytest.MonkeyPatch,
    caplog: pytest.LogCaptureFixture,
):
    mod = _load_script_module()

    def handler(request: httpx.Request) -> httpx.Response:
        if request.method == "GET" and request.url.path == "/api/v1/course":
            # Primeira chamada de probe retorna 404; requisições do benchmark retornam 200
            if not getattr(handler, "seeded", False):
                return httpx.Response(404)
            return httpx.Response(200, json={})
        if request.method == "POST" and request.url.path == "/api/v1/admin/course":
            handler.seeded = True  # type: ignore[attr-defined]
            return httpx.Response(201, json={"id": "course-123"})
        if request.method == "DELETE" and request.url.path == "/api/v1/admin/course/course-123":
            return httpx.Response(500)
        return httpx.Response(200)

    transport = httpx.MockTransport(handler)
    original_async_client = mod.httpx.AsyncClient

    def client_factory(**kwargs):
        kwargs["transport"] = transport
        return original_async_client(**kwargs)

    monkeypatch.setattr(mod.httpx, "AsyncClient", client_factory)

    cfg = mod.BenchmarkConfig(
        base_url="http://testserver",
        ws_url="ws://testserver",
        email="coordenacao@fatec.sp.gov.br",
        password="Admin@DSM2026",
        mqtt_host="127.0.0.1",
        mqtt_port=1883,
        mqtt_user="simulator_user",
        mqtt_password="simulator_pass_dev",
        mqtt_topic="dsm/prod/totem/presenca/evento",
        events=1,
        interval_ms=0.0,
        http_requests=2,
        concurrency=2,
        endpoints=("/api/v1/course",),
        output_dir=Path("docs/reports"),
        ws_timeout=5.0,
    )

    with caplog.at_level(logging.WARNING, logger="measure_latency"):
        result = await mod.measure_http_latency(cfg, "jwt-token")
    assert result.passed is True
    assert any("HTTP 500" in rec.message for rec in caplog.records)


def test_main_handles_expected_cli_and_runtime_errors(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
):
    mod = _load_script_module()

    assert mod.main(["--events", "0"]) == 2
    assert "--events" in capsys.readouterr().err

    async def failing_execute(_cfg):
        raise httpx.ConnectError("connection refused")

    monkeypatch.setattr(mod, "execute_benchmark", failing_execute)
    assert mod.main(["--events", "1", "--http-requests", "1"]) == 1
    assert "connection refused" in capsys.readouterr().err
