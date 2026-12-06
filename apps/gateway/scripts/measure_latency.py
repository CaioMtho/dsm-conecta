from __future__ import annotations

import argparse
import asyncio
import json
import logging
import math
import os
import sys
import time
from collections import Counter
from collections.abc import Awaitable, Callable
from contextlib import suppress
from dataclasses import asdict, dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from urllib.parse import urlencode
from uuid import uuid4

import aiomqtt
import httpx
import websockets
from schemas import EventCategory, EventSource, TelemetryEvent

logger = logging.getLogger("measure_latency")

RNF04_P95_LIMIT_MS = 500.0
RNF05_P95_LIMIT_MS = 3000.0
RNF05_MAX_LIMIT_MS = 3000.0
DEFAULT_HTTP_ENDPOINTS = (
    "/api/v1/course",
    "/api/v1/projects",
    "/api/v1/admin/metrics/realtime",
)


@dataclass(frozen=True)
class LatencyStats:
    count: int
    min_ms: float
    p50_ms: float
    p95_ms: float
    p99_ms: float
    max_ms: float
    mean_ms: float


@dataclass(frozen=True)
class WsMqttResult:
    expected_events: int
    received_events: int
    latencies_ms: list[float]
    stats: LatencyStats
    passed: bool


@dataclass(frozen=True)
class EndpointHttpStats:
    endpoint: str
    requests: int
    status_counts: dict[int, int]
    error_count: int
    stats: LatencyStats


@dataclass(frozen=True)
class HttpBenchmarkResult:
    total_requests: int
    concurrency: int
    error_count: int
    latencies_ms: list[float]
    stats: LatencyStats
    per_endpoint: dict[str, EndpointHttpStats]
    passed: bool


@dataclass(frozen=True)
class BenchmarkConfig:
    base_url: str
    ws_url: str
    email: str
    password: str
    mqtt_host: str
    mqtt_port: int
    mqtt_user: str
    mqtt_password: str
    mqtt_topic: str
    events: int
    interval_ms: float
    http_requests: int
    concurrency: int
    endpoints: tuple[str, ...]
    output_dir: Path
    ws_timeout: float


def load_dotenv_file(env_path: Path | None = None) -> None:
    target = env_path or Path(".env")
    if not target.is_file():
        return
    for raw_line in target.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip("\"'"))


def derive_ws_url(base_url: str) -> str:
    cleaned = base_url.rstrip("/")
    if cleaned.startswith("https://"):
        return "wss://" + cleaned.removeprefix("https://")
    if cleaned.startswith("http://"):
        return "ws://" + cleaned.removeprefix("http://")
    return cleaned


def percentile(sorted_values: list[float], pct: float) -> float:
    if not sorted_values:
        return 0.0
    if len(sorted_values) == 1:
        return sorted_values[0]
    rank = (pct / 100.0) * (len(sorted_values) - 1)
    low = math.floor(rank)
    high = math.ceil(rank)
    if low == high:
        return sorted_values[low]
    weight = rank - low
    return sorted_values[low] * (1.0 - weight) + sorted_values[high] * weight


def compute_latency_stats(values_ms: list[float]) -> LatencyStats:
    if not values_ms:
        return LatencyStats(
            count=0,
            min_ms=0.0,
            p50_ms=0.0,
            p95_ms=0.0,
            p99_ms=0.0,
            max_ms=0.0,
            mean_ms=0.0,
        )
    ordered = sorted(values_ms)
    return LatencyStats(
        count=len(ordered),
        min_ms=round(ordered[0], 3),
        p50_ms=round(percentile(ordered, 50), 3),
        p95_ms=round(percentile(ordered, 95), 3),
        p99_ms=round(percentile(ordered, 99), 3),
        max_ms=round(ordered[-1], 3),
        mean_ms=round(sum(ordered) / len(ordered), 3),
    )


def check_rnf05(stats: LatencyStats, *, expected_events: int) -> bool:
    return (
        stats.count >= expected_events
        and stats.p95_ms <= RNF05_P95_LIMIT_MS
        and stats.max_ms <= RNF05_MAX_LIMIT_MS
    )


def check_rnf04(stats: LatencyStats, *, error_count: int) -> bool:
    return error_count == 0 and stats.count > 0 and stats.p95_ms <= RNF04_P95_LIMIT_MS


async def authenticate(config: BenchmarkConfig) -> str:
    async with httpx.AsyncClient(
        base_url=config.base_url,
        timeout=10.0,
        trust_env=False,
    ) as client:
        resp = await client.post(
            "/api/v1/auth/login",
            json={"email": config.email, "password": config.password},
        )
        resp.raise_for_status()
        return str(resp.json()["access_token"])


async def measure_ws_mqtt_latency(
    config: BenchmarkConfig,
    token: str,
) -> WsMqttResult:
    query = urlencode({"window": "5m", "token": token})
    ws_uri = f"{config.ws_url}/api/v1/ws/metrics?{query}"
    benchmark_event_ref = str(uuid4())
    session_id = str(uuid4())

    published_times: dict[int, float] = {}
    latencies_ms: dict[int, float] = {}
    observed_count = 0
    done_event = asyncio.Event()

    async with websockets.connect(ws_uri, proxy=None, open_timeout=10.0) as ws:
        initial_raw = await asyncio.wait_for(ws.recv(), timeout=10.0)
        initial_frame = json.loads(initial_raw)
        if initial_frame.get("type") != "snapshot":
            raise RuntimeError(
                f"Esperado frame inicial 'snapshot', obtido: {initial_frame!r}"
            )
        baseline_count = int(
            initial_frame["data"].get("event_checkins", {}).get(benchmark_event_ref, 0)
        )

        async def _receive_loop() -> None:
            nonlocal observed_count
            while not done_event.is_set():
                raw = await ws.recv()
                t_ws = time.perf_counter()
                frame = json.loads(raw)
                if frame.get("type") != "metrics_update":
                    continue
                current_total = int(
                    frame["data"].get("event_checkins", {}).get(benchmark_event_ref, 0)
                )
                delta_count = current_total - baseline_count
                if delta_count > observed_count:
                    upper = min(delta_count, config.events)
                    for idx in range(observed_count + 1, upper + 1):
                        pub_ts = published_times.get(idx)
                        if pub_ts is not None:
                            latencies_ms[idx] = (t_ws - pub_ts) * 1000.0
                    observed_count = upper
                    if observed_count >= config.events:
                        done_event.set()

        receiver_task = asyncio.create_task(_receive_loop())
        try:
            async with aiomqtt.Client(
                hostname=config.mqtt_host,
                port=config.mqtt_port,
                username=config.mqtt_user or None,
                password=config.mqtt_password or None,
            ) as mqtt_client:
                for idx in range(1, config.events + 1):
                    event = TelemetryEvent(
                        schema_version="1.0",
                        timestamp=datetime.now(UTC),
                        event_id=str(uuid4()),
                        session_id=session_id,
                        source=EventSource.SENSOR_SIMULATOR,
                        category=EventCategory.PRESENCA_EVENTO,
                        payload={
                            "event_id": benchmark_event_ref,
                            "method": "qr_code",
                        },
                    )
                    payload = event.model_dump_json().encode("utf-8")
                    published_times[idx] = time.perf_counter()
                    await mqtt_client.publish(config.mqtt_topic, payload=payload, qos=1)
                    if idx < config.events and config.interval_ms > 0:
                        await asyncio.sleep(config.interval_ms / 1000.0)

            done_wait_task = asyncio.create_task(done_event.wait())
            try:
                done, _ = await asyncio.wait(
                    {done_wait_task, receiver_task},
                    timeout=config.ws_timeout,
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if receiver_task in done and not receiver_task.cancelled():
                    exc = receiver_task.exception()
                    if exc is not None:
                        raise exc
            finally:
                if not done_wait_task.done():
                    done_wait_task.cancel()
                    with suppress(asyncio.CancelledError):
                        await done_wait_task
        finally:
            receiver_task.cancel()
            with suppress(asyncio.CancelledError):
                await receiver_task

    ordered_latencies = [latencies_ms[i] for i in sorted(latencies_ms)]
    stats = compute_latency_stats(ordered_latencies)
    passed = check_rnf05(stats, expected_events=config.events)
    return WsMqttResult(
        expected_events=config.events,
        received_events=len(ordered_latencies),
        latencies_ms=ordered_latencies,
        stats=stats,
        passed=passed,
    )


async def _ensure_course_seed(
    client: httpx.AsyncClient,
) -> str | None:
    probe = await client.get("/api/v1/course")
    if probe.status_code != 404:
        return None
    created = await client.post(
        "/api/v1/admin/course",
        json={
            "slug": f"dsm-benchmark-{uuid4().hex[:8]}",
            "title": "Desenvolvimento de Software Multiplataforma",
            "summary": "Curso superior de tecnologia da Fatec.",
            "graduate_profile": "Profissional apto a desenvolver soluções multiplataforma.",
            "duration_semesters": 6,
            "shifts": ["Noturno"],
            "admission_forms": ["Vestibular"],
            "status": "publicado",
        },
    )
    if created.status_code == 201:
        return str(created.json()["id"])
    return None


async def measure_http_latency(
    config: BenchmarkConfig,
    token: str,
) -> HttpBenchmarkResult:
    semaphore = asyncio.Semaphore(config.concurrency)
    headers = {"Authorization": f"Bearer {token}"}
    results: list[tuple[str, int, float]] = []

    async with httpx.AsyncClient(
        base_url=config.base_url,
        headers=headers,
        timeout=10.0,
        trust_env=False,
    ) as client:
        seeded_course_id: str | None = None
        if "/api/v1/course" in config.endpoints:
            seeded_course_id = await _ensure_course_seed(client)

        try:
            async def _hit(endpoint: str) -> None:
                async with semaphore:
                    t0 = time.perf_counter()
                    try:
                        resp = await client.get(endpoint)
                        status_code = resp.status_code
                    except httpx.HTTPError:
                        status_code = 0
                    elapsed_ms = (time.perf_counter() - t0) * 1000.0
                    results.append((endpoint, status_code, elapsed_ms))

            tasks = [
                asyncio.create_task(
                    _hit(config.endpoints[i % len(config.endpoints)])
                )
                for i in range(config.http_requests)
            ]
            await asyncio.gather(*tasks)
        finally:
            if seeded_course_id is not None:
                try:
                    del_resp = await client.delete(
                        f"/api/v1/admin/course/{seeded_course_id}"
                    )
                    if del_resp.status_code != 204:
                        logger.warning(
                            "Falha ao remover curso temporário de benchmark (%s): HTTP %s",
                            seeded_course_id,
                            del_resp.status_code,
                        )
                except httpx.HTTPError as exc:
                    logger.warning(
                        "Erro HTTP ao remover curso temporário de benchmark (%s): %s",
                        seeded_course_id,
                        exc,
                    )

    all_latencies = [lat for _, _, lat in results]
    total_errors = sum(1 for _, status, _ in results if status != 200)
    overall_stats = compute_latency_stats(all_latencies)

    per_endpoint: dict[str, EndpointHttpStats] = {}
    for ep in config.endpoints:
        ep_rows = [(status, lat) for path, status, lat in results if path == ep]
        ep_statuses = Counter(status for status, _ in ep_rows)
        ep_errors = sum(1 for status, _ in ep_rows if status != 200)
        ep_latencies = [lat for _, lat in ep_rows]
        per_endpoint[ep] = EndpointHttpStats(
            endpoint=ep,
            requests=len(ep_rows),
            status_counts=dict(sorted(ep_statuses.items())),
            error_count=ep_errors,
            stats=compute_latency_stats(ep_latencies),
        )

    passed = check_rnf04(overall_stats, error_count=total_errors)
    return HttpBenchmarkResult(
        total_requests=config.http_requests,
        concurrency=config.concurrency,
        error_count=total_errors,
        latencies_ms=all_latencies,
        stats=overall_stats,
        per_endpoint=per_endpoint,
        passed=passed,
    )


def build_report_payload(
    config: BenchmarkConfig,
    ws_result: WsMqttResult,
    http_result: HttpBenchmarkResult,
    generated_at: datetime,
) -> dict[str, Any]:
    return {
        "generated_at": generated_at.isoformat(),
        "target": {
            "base_url": config.base_url,
            "ws_url": config.ws_url,
            "mqtt_host": config.mqtt_host,
            "mqtt_port": config.mqtt_port,
            "mqtt_topic": config.mqtt_topic,
        },
        "rnf05": {
            "description": "Streaming WebSocket ponta a ponta (MQTT -> Gateway -> WS)",
            "limits_ms": {
                "p95_max": RNF05_P95_LIMIT_MS,
                "max": RNF05_MAX_LIMIT_MS,
            },
            "expected_events": ws_result.expected_events,
            "received_events": ws_result.received_events,
            "interval_ms": config.interval_ms,
            "stats_ms": asdict(ws_result.stats),
            "passed": ws_result.passed,
        },
        "rnf04": {
            "description": "Latência HTTP sob concorrência",
            "limits_ms": {"p95_max": RNF04_P95_LIMIT_MS},
            "total_requests": http_result.total_requests,
            "concurrency": http_result.concurrency,
            "error_count": http_result.error_count,
            "stats_ms": asdict(http_result.stats),
            "per_endpoint": {
                ep: {
                    "requests": data.requests,
                    "status_counts": data.status_counts,
                    "error_count": data.error_count,
                    "stats_ms": asdict(data.stats),
                }
                for ep, data in http_result.per_endpoint.items()
            },
            "passed": http_result.passed,
        },
        "overall_passed": ws_result.passed and http_result.passed,
    }


def render_markdown_report(report: dict[str, Any]) -> str:
    rnf05 = report["rnf05"]
    rnf04 = report["rnf04"]
    ws_stats = rnf05["stats_ms"]
    http_stats = rnf04["stats_ms"]

    lines = [
        "# Relatório de Benchmark de Latência — Iteração 4 (Issue #39)",
        "",
        f"- Gerado em: `{report['generated_at']}`",
        f"- Alvo HTTP/WS: `{report['target']['base_url']}` / `{report['target']['ws_url']}`",
        f"- Broker MQTT: `{report['target']['mqtt_host']}:{report['target']['mqtt_port']}` (`{report['target']['mqtt_topic']}`)",
        f"- Resultado Geral: **{'APROVADO' if report['overall_passed'] else 'REPROVADO'}**",
        "",
        "## 1. Streaming WebSocket em Tempo Real (RNF05: p95 <= 3000 ms, max <= 3000 ms)",
        "",
        f"- Eventos publicados: **{rnf05['expected_events']}** (intervalo de {rnf05['interval_ms']} ms)",
        f"- Eventos recebidos via WebSocket: **{rnf05['received_events']}**",
        f"- Status RNF05: **{'APROVADO' if rnf05['passed'] else 'REPROVADO'}**",
        "",
        "| Métrica | Valor (ms) |",
        "| :--- | ---: |",
        f"| min | {ws_stats['min_ms']:.3f} |",
        f"| p50 | {ws_stats['p50_ms']:.3f} |",
        f"| p95 | {ws_stats['p95_ms']:.3f} |",
        f"| p99 | {ws_stats['p99_ms']:.3f} |",
        f"| max | {ws_stats['max_ms']:.3f} |",
        f"| média | {ws_stats['mean_ms']:.3f} |",
        "",
        "## 2. Requisições HTTP Concorrentes (RNF04: p95 <= 500 ms)",
        "",
        f"- Total de requisições: **{rnf04['total_requests']}** (concorrência **{rnf04['concurrency']}**)",
        f"- Erros (status != 200): **{rnf04['error_count']}**",
        f"- Status RNF04: **{'APROVADO' if rnf04['passed'] else 'REPROVADO'}**",
        "",
        "| Escopo | Req | Erros | min (ms) | p50 (ms) | p95 (ms) | p99 (ms) | max (ms) |",
        "| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        (
            f"| **Total consolidado** | {rnf04['total_requests']} | {rnf04['error_count']} | "
            f"{http_stats['min_ms']:.3f} | {http_stats['p50_ms']:.3f} | "
            f"{http_stats['p95_ms']:.3f} | {http_stats['p99_ms']:.3f} | "
            f"{http_stats['max_ms']:.3f} |"
        ),
    ]

    for ep, data in rnf04["per_endpoint"].items():
        st = data["stats_ms"]
        lines.append(
            f"| `{ep}` | {data['requests']} | {data['error_count']} | "
            f"{st['min_ms']:.3f} | {st['p50_ms']:.3f} | {st['p95_ms']:.3f} | "
            f"{st['p99_ms']:.3f} | {st['max_ms']:.3f} |"
        )

    lines.append("")
    return "\n".join(lines)


async def execute_benchmark(
    config: BenchmarkConfig,
    *,
    login_fn: Callable[[BenchmarkConfig], Awaitable[str]] = authenticate,
    ws_mqtt_fn: Callable[[BenchmarkConfig, str], Awaitable[WsMqttResult]] = measure_ws_mqtt_latency,
    http_fn: Callable[[BenchmarkConfig, str], Awaitable[HttpBenchmarkResult]] = measure_http_latency,
) -> int:
    token = await login_fn(config)
    ws_result = await ws_mqtt_fn(config, token)
    http_result = await http_fn(config, token)

    generated_at = datetime.now(UTC)
    report = build_report_payload(config, ws_result, http_result, generated_at)
    markdown = render_markdown_report(report)

    config.output_dir.mkdir(parents=True, exist_ok=True)
    json_path = config.output_dir / "latency_benchmark_report.json"
    md_path = config.output_dir / "latency_benchmark_report.md"

    json_path.write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    md_path.write_text(markdown, encoding="utf-8")

    print(f"Relatório JSON salvo em: {json_path}")
    print(f"Relatório Markdown salvo em: {md_path}")
    print(
        f"RNF05 (WS/MQTT): {'PASS' if ws_result.passed else 'FAIL'} "
        f"[p95={ws_result.stats.p95_ms:.2f}ms, max={ws_result.stats.max_ms:.2f}ms, "
        f"events={ws_result.received_events}/{ws_result.expected_events}]"
    )
    print(
        f"RNF04 (HTTP): {'PASS' if http_result.passed else 'FAIL'} "
        f"[p95={http_result.stats.p95_ms:.2f}ms, errors={http_result.error_count}/{http_result.total_requests}]"
    )

    return 0 if report["overall_passed"] else 1


def parse_args(argv: list[str] | None = None) -> BenchmarkConfig:
    load_dotenv_file()
    parser = argparse.ArgumentParser(
        description="Medição automatizada de latência HTTP e WebSocket/MQTT (RNF04 / RNF05)"
    )
    parser.add_argument(
        "--base-url",
        default=os.getenv("GATEWAY_BASE_URL", "http://127.0.0.1:80"),
    )
    parser.add_argument("--ws-url", default=os.getenv("GATEWAY_WS_URL"))
    parser.add_argument(
        "--email",
        default=os.getenv("ADMIN_INITIAL_EMAIL", "coordenacao@fatec.sp.gov.br"),
    )
    parser.add_argument(
        "--password",
        default=os.getenv("ADMIN_INITIAL_PASSWORD", "Admin@DSM2026"),
    )
    parser.add_argument(
        "--mqtt-host",
        default=os.getenv("MQTT_BROKER_HOST", "127.0.0.1"),
    )
    parser.add_argument(
        "--mqtt-port",
        type=int,
        default=int(os.getenv("MQTT_BROKER_PORT", "1883")),
    )
    parser.add_argument(
        "--mqtt-user",
        default=os.getenv("MQTT_SIMULATOR_USER", "simulator_user"),
    )
    parser.add_argument(
        "--mqtt-password",
        default=os.getenv("MQTT_SIMULATOR_PASSWORD", "simulator_pass_dev"),
    )
    parser.add_argument(
        "--mqtt-topic",
        default=os.getenv("BENCHMARK_MQTT_TOPIC", "dsm/prod/totem/presenca/evento"),
    )
    parser.add_argument("--events", type=int, default=100)
    parser.add_argument("--interval-ms", type=float, default=50.0)
    parser.add_argument("--http-requests", type=int, default=200)
    parser.add_argument("--concurrency", type=int, default=20)
    parser.add_argument(
        "--endpoints",
        default=",".join(DEFAULT_HTTP_ENDPOINTS),
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("docs/reports"),
    )
    parser.add_argument("--ws-timeout", type=float, default=15.0)

    args = parser.parse_args(argv)
    if args.events <= 0:
        raise ValueError("--events deve ser maior que zero.")
    if args.interval_ms < 0:
        raise ValueError("--interval-ms deve ser >= 0.")
    if args.http_requests <= 0:
        raise ValueError("--http-requests deve ser maior que zero.")
    if args.concurrency <= 0:
        raise ValueError("--concurrency deve ser maior que zero.")

    endpoints = tuple(
        ep.strip() for ep in args.endpoints.split(",") if ep.strip()
    )
    if not endpoints:
        raise ValueError("--endpoints deve conter ao menos um caminho HTTP.")

    base_url = args.base_url.rstrip("/")
    ws_url = (args.ws_url or derive_ws_url(base_url)).rstrip("/")

    return BenchmarkConfig(
        base_url=base_url,
        ws_url=ws_url,
        email=args.email,
        password=args.password,
        mqtt_host=args.mqtt_host,
        mqtt_port=args.mqtt_port,
        mqtt_user=args.mqtt_user,
        mqtt_password=args.mqtt_password,
        mqtt_topic=args.mqtt_topic,
        events=args.events,
        interval_ms=args.interval_ms,
        http_requests=args.http_requests,
        concurrency=args.concurrency,
        endpoints=endpoints,
        output_dir=args.output_dir,
        ws_timeout=args.ws_timeout,
    )


def main(argv: list[str] | None = None) -> int:
    try:
        config = parse_args(argv)
    except ValueError as exc:
        print(f"Erro nos argumentos de benchmark: {exc}", file=sys.stderr)
        return 2

    try:
        return asyncio.run(execute_benchmark(config))
    except (
        ValueError,
        httpx.HTTPError,
        aiomqtt.MqttError,
        websockets.WebSocketException,
        OSError,
        TimeoutError,
        RuntimeError,
    ) as exc:
        print(f"Falha ao executar benchmark de latência: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    raise SystemExit(main())
