from __future__ import annotations

import argparse
import asyncio
import json
import logging
import math
import os
import platform
import re
import socket
import sys
import time
from collections import Counter, defaultdict
from collections.abc import AsyncIterator, Awaitable, Callable, Iterator, Sequence
from contextlib import suppress
from dataclasses import asdict, dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from uuid import uuid4

import aiomqtt
import asyncpg
import httpx
import matplotlib
import websockets
from schemas import EventCategory, EventSource, TelemetryEvent

matplotlib.use("Agg")
import matplotlib.pyplot as plt

logger = logging.getLogger("simulator.load_test")

RNF04_HTTP_P95_LIMIT_MS = 500.0
RNF05_WS_P95_LIMIT_MS = 3000.0
THROUGHPUT_TOLERANCE_RATIO = 0.98

DEFAULT_HTTP_ENDPOINTS = (
    "/api/v1/course",
    "/api/v1/projects",
    "/api/v1/metrics/public",
)
DEFAULT_CONTAINERS = (
    "dsm_broker",
    "dsm_ingestor",
    "dsm_gateway",
    "dsm_db",
    "dsm_nginx",
)
LOAD_SCREENS = ("home", "mapa_estandes", "agenda", "projetos", "sobre")
LOAD_SOURCES = (
    EventSource.APP_MOBILE,
    EventSource.APP_WEB,
    EventSource.APP_DESKTOP,
)

_MEM_PATTERN = re.compile(r"^\s*([0-9]+(?:\.[0-9]+)?)\s*([a-zA-Z]+)\s*$")
_UNIT_TO_MIB: dict[str, float] = {
    "B": 1.0 / (1024.0 * 1024.0),
    "KiB": 1.0 / 1024.0,
    "MiB": 1.0,
    "GiB": 1024.0,
    "TiB": 1024.0 * 1024.0,
    "kB": 1_000.0 / (1024.0 * 1024.0),
    "KB": 1_000.0 / (1024.0 * 1024.0),
    "MB": 1_000_000.0 / (1024.0 * 1024.0),
    "GB": 1_000_000_000.0 / (1024.0 * 1024.0),
    "TB": 1_000_000_000_000.0 / (1024.0 * 1024.0),
}


@dataclass(frozen=True)
class LoadTestConfig:
    clients: int
    rate: float
    duration: float
    qos: int
    mqtt_host: str
    mqtt_port: int
    mqtt_user: str
    mqtt_password: str
    mqtt_topic: str
    api_url: str
    ws_url: str
    admin_email: str
    admin_password: str
    ws_token: str | None
    dsn: str
    output_dir: Path
    http_concurrency: int
    http_interval: float
    ws_probe_interval: float
    connect_batch_size: int
    connect_batch_delay: float
    drain_timeout: float
    stats_interval: float
    containers: tuple[str, ...]
    notes_file: Path | None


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
class DeliveryAudit:
    published_puback: int
    persisted_total: int
    persisted_distinct: int
    publish_errors: int
    lost_messages: int
    loss_rate_pct: float
    duplicate_messages: int
    duplication_rate_pct: float
    passed_zero_loss: bool
    passed_zero_duplicates: bool


@dataclass(frozen=True)
class ContainerStatSample:
    elapsed_s: float
    container: str
    cpu_pct: float
    mem_mib: float


@dataclass(frozen=True)
class EndpointStats:
    endpoint: str
    requests: int
    error_count: int
    status_counts: dict[int, int]
    stats: LatencyStats


@dataclass(frozen=True)
class HttpLoadResult:
    total_requests: int
    error_count: int
    concurrency: int
    stats: LatencyStats
    per_endpoint: dict[str, EndpointStats]
    series: list[dict[str, float]]


@dataclass(frozen=True)
class WsLoadResult:
    probes_sent: int
    probes_received: int
    stats: LatencyStats
    series: list[dict[str, float]]


@dataclass(frozen=True)
class MqttLoadResult:
    peak_connected_clients: int
    connection_errors: int
    ramp_up_seconds: float
    actual_duration_seconds: float
    published_event_ids: list[str]
    publish_errors: int
    published_per_second: list[dict[str, int]]
    start_wall_epoch: float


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


def build_dsn() -> str:
    explicit_url = os.getenv("DATABASE_URL")
    if explicit_url:
        return explicit_url.replace("postgresql+asyncpg://", "postgresql://", 1)
    user = os.getenv("POSTGRES_USER", "dsm_user")
    password = os.getenv("POSTGRES_PASSWORD", "dsm_password")
    host = os.getenv("POSTGRES_HOST", "localhost")
    port = os.getenv("POSTGRES_PORT", "5432")
    db = os.getenv("POSTGRES_DB", "dsm_conecta")
    return f"postgresql://{user}:{password}@{host}:{port}/{db}"


def parse_args(argv: list[str] | None = None) -> LoadTestConfig:
    load_dotenv_file()
    parser = argparse.ArgumentParser(
        description=(
            "Gerador de carga distribuída MQTT + HTTP + WebSocket "
            "para validação de escala (Issue #52)"
        )
    )
    parser.add_argument(
        "--clients",
        type=int,
        default=int(os.getenv("LOAD_TEST_CLIENTS", "1000")),
    )
    parser.add_argument(
        "--rate",
        type=float,
        default=float(os.getenv("LOAD_TEST_RATE", "50.0")),
    )
    parser.add_argument(
        "--duration",
        type=float,
        default=float(os.getenv("LOAD_TEST_DURATION", "180.0")),
    )
    parser.add_argument(
        "--qos",
        type=int,
        choices=(0, 1, 2),
        default=int(os.getenv("LOAD_TEST_QOS", "1")),
    )
    parser.add_argument("--mqtt-host", default=os.getenv("MQTT_HOST", "localhost"))
    parser.add_argument(
        "--mqtt-port",
        type=int,
        default=int(os.getenv("MQTT_PORT", "1883")),
    )
    parser.add_argument(
        "--mqtt-user",
        default=os.getenv("MQTT_APP_USER", "app_user"),
    )
    parser.add_argument(
        "--mqtt-password",
        default=os.getenv("MQTT_APP_PASSWORD", "app_pass_dev"),
    )
    parser.add_argument(
        "--mqtt-topic",
        default=os.getenv("LOAD_TEST_MQTT_TOPIC", "dsm/prod/app/loadtest/interacao"),
    )
    parser.add_argument(
        "--api-url",
        default=os.getenv("LOAD_TEST_API_URL", "http://localhost"),
    )
    parser.add_argument(
        "--ws-url",
        default=os.getenv(
            "LOAD_TEST_WS_URL",
            "ws://localhost/api/v1/ws/metrics?window=5m",
        ),
    )
    parser.add_argument(
        "--admin-email",
        default=os.getenv("ADMIN_INITIAL_EMAIL", "coordenacao@fatec.sp.gov.br"),
    )
    parser.add_argument(
        "--admin-password",
        default=os.getenv("ADMIN_INITIAL_PASSWORD", "Admin@DSM2026"),
    )
    parser.add_argument(
        "--ws-token",
        default=os.getenv("LOAD_TEST_WS_TOKEN") or None,
    )
    parser.add_argument("--dsn", default=build_dsn())
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path(os.getenv("LOAD_TEST_OUTPUT_DIR", "docs/reports")),
    )
    parser.add_argument("--http-concurrency", type=int, default=10)
    parser.add_argument("--http-interval", type=float, default=0.1)
    parser.add_argument("--ws-probe-interval", type=float, default=1.0)
    parser.add_argument("--connect-batch-size", type=int, default=50)
    parser.add_argument("--connect-batch-delay", type=float, default=0.05)
    parser.add_argument("--drain-timeout", type=float, default=15.0)
    parser.add_argument("--stats-interval", type=float, default=5.0)
    parser.add_argument(
        "--containers",
        default=",".join(DEFAULT_CONTAINERS),
    )
    parser.add_argument("--notes-file", type=Path, default=None)

    args = parser.parse_args(argv)

    if args.clients <= 0:
        raise ValueError("--clients deve ser maior que zero.")
    if args.rate <= 0:
        raise ValueError("--rate deve ser maior que zero.")
    if args.duration <= 0:
        raise ValueError("--duration deve ser maior que zero.")
    if args.mqtt_port <= 0:
        raise ValueError("--mqtt-port deve ser maior que zero.")
    if args.http_concurrency <= 0:
        raise ValueError("--http-concurrency deve ser maior que zero.")
    if args.http_interval < 0:
        raise ValueError("--http-interval deve ser >= 0.")
    if args.ws_probe_interval <= 0:
        raise ValueError("--ws-probe-interval deve ser maior que zero.")
    if args.connect_batch_size <= 0:
        raise ValueError("--connect-batch-size deve ser maior que zero.")
    if args.connect_batch_delay < 0:
        raise ValueError("--connect-batch-delay deve ser >= 0.")
    if args.drain_timeout < 0:
        raise ValueError("--drain-timeout deve ser >= 0.")
    if args.stats_interval <= 0:
        raise ValueError("--stats-interval deve ser maior que zero.")

    containers = tuple(c.strip() for c in args.containers.split(",") if c.strip())
    dsn = args.dsn.replace("postgresql+asyncpg://", "postgresql://", 1)

    return LoadTestConfig(
        clients=args.clients,
        rate=args.rate,
        duration=args.duration,
        qos=args.qos,
        mqtt_host=args.mqtt_host,
        mqtt_port=args.mqtt_port,
        mqtt_user=args.mqtt_user,
        mqtt_password=args.mqtt_password,
        mqtt_topic=args.mqtt_topic,
        api_url=args.api_url.rstrip("/"),
        ws_url=args.ws_url,
        admin_email=args.admin_email,
        admin_password=args.admin_password,
        ws_token=args.ws_token,
        dsn=dsn,
        output_dir=args.output_dir,
        http_concurrency=args.http_concurrency,
        http_interval=args.http_interval,
        ws_probe_interval=args.ws_probe_interval,
        connect_batch_size=args.connect_batch_size,
        connect_batch_delay=args.connect_batch_delay,
        drain_timeout=args.drain_timeout,
        stats_interval=args.stats_interval,
        containers=containers,
        notes_file=args.notes_file,
    )


def percentile(values: Sequence[float], p: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    if len(ordered) == 1:
        return float(ordered[0])
    rank = (p / 100.0) * (len(ordered) - 1)
    low = math.floor(rank)
    high = math.ceil(rank)
    if low == high:
        return float(ordered[low])
    weight = rank - low
    return float(ordered[low] * (1.0 - weight) + ordered[high] * weight)


def compute_latency_stats(samples_ms: Sequence[float]) -> LatencyStats:
    if not samples_ms:
        return LatencyStats(
            count=0,
            min_ms=0.0,
            p50_ms=0.0,
            p95_ms=0.0,
            p99_ms=0.0,
            max_ms=0.0,
            mean_ms=0.0,
        )
    ordered = sorted(float(v) for v in samples_ms)
    return LatencyStats(
        count=len(ordered),
        min_ms=round(ordered[0], 3),
        p50_ms=round(percentile(ordered, 50.0), 3),
        p95_ms=round(percentile(ordered, 95.0), 3),
        p99_ms=round(percentile(ordered, 99.0), 3),
        max_ms=round(ordered[-1], 3),
        mean_ms=round(sum(ordered) / len(ordered), 3),
    )


def compute_delivery_audit(
    published_puback: int,
    persisted_total: int,
    persisted_distinct: int,
    publish_errors: int = 0,
) -> DeliveryAudit:
    lost = max(0, published_puback - persisted_distinct)
    if published_puback > 0:
        loss_pct = (lost / published_puback) * 100.0
    elif publish_errors > 0:
        loss_pct = 100.0
    else:
        loss_pct = 0.0

    duplicates = max(0, persisted_total - persisted_distinct)
    dup_pct = (duplicates / persisted_total) * 100.0 if persisted_total > 0 else 0.0

    passed_zero_loss = published_puback > 0 and lost == 0 and publish_errors == 0
    passed_zero_duplicates = duplicates == 0

    return DeliveryAudit(
        published_puback=published_puback,
        persisted_total=persisted_total,
        persisted_distinct=persisted_distinct,
        publish_errors=publish_errors,
        lost_messages=lost,
        loss_rate_pct=round(loss_pct, 4),
        duplicate_messages=duplicates,
        duplication_rate_pct=round(dup_pct, 4),
        passed_zero_loss=passed_zero_loss,
        passed_zero_duplicates=passed_zero_duplicates,
    )


class RateScheduler:
    def __init__(self, rate: float, duration: float, client_count: int) -> None:
        if rate <= 0:
            raise ValueError("rate deve ser maior que zero.")
        if duration <= 0:
            raise ValueError("duration deve ser maior que zero.")
        if client_count <= 0:
            raise ValueError("client_count deve ser maior que zero.")
        self.rate = float(rate)
        self.duration = float(duration)
        self.client_count = int(client_count)
        self.total_messages = max(1, math.ceil(self.rate * self.duration))

    def schedule(self) -> Iterator[tuple[int, float, int]]:
        for seq in range(self.total_messages):
            yield (seq, seq / self.rate, seq % self.client_count)

    async def iter_scheduled(
        self,
        *,
        clock: Callable[[], float] = time.monotonic,
        sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ) -> AsyncIterator[tuple[int, float, int]]:
        start = clock()
        for seq, target_elapsed, client_idx in self.schedule():
            wait_s = (start + target_elapsed) - clock()
            if wait_s > 0:
                await sleep(wait_s)
            yield (seq, target_elapsed, client_idx)


def parse_docker_memory_mib(raw: str) -> float:
    head = raw.split("/", 1)[0].strip()
    match = _MEM_PATTERN.match(head)
    if not match:
        raise ValueError(f"Formato de memória inválido: {raw!r}")
    value = float(match.group(1))
    unit = match.group(2)
    factor = _UNIT_TO_MIB.get(unit)
    if factor is None:
        raise ValueError(f"Unidade de memória não suportada: {unit!r}")
    return value * factor


def parse_docker_stats_output(
    stdout: str,
    containers: Sequence[str],
    elapsed_s: float,
) -> list[ContainerStatSample]:
    target_set = set(containers)
    samples: list[ContainerStatSample] = []
    for raw_line in stdout.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        name = parts[0].strip().lstrip("/")
        if target_set and name not in target_set:
            continue
        try:
            cpu_pct = float(parts[1].strip().rstrip("%"))
            mem_mib = parse_docker_memory_mib(parts[2].strip())
        except ValueError:
            continue
        samples.append(
            ContainerStatSample(
                elapsed_s=round(elapsed_s, 3),
                container=name,
                cpu_pct=round(cpu_pct, 3),
                mem_mib=round(mem_mib, 3),
            )
        )
    return samples


def build_telemetry_event(
    session_id: str,
    run_id: str,
    seq: int,
    probe_ref: str | None = None,
) -> tuple[str, str]:
    event_id = str(uuid4())
    source = LOAD_SOURCES[seq % len(LOAD_SOURCES)]
    if probe_ref is not None:
        category = EventCategory.PRESENCA_EVENTO
        payload: dict[str, Any] = {
            "event_id": probe_ref,
            "load_test_run_id": run_id,
            "seq": seq,
        }
    else:
        category = EventCategory.INTERACAO_TELA
        payload = {
            "screen_name": LOAD_SCREENS[seq % len(LOAD_SCREENS)],
            "load_test_run_id": run_id,
            "seq": seq,
        }

    event = TelemetryEvent(
        schema_version="1.0",
        timestamp=datetime.now(UTC),
        event_id=event_id,
        session_id=session_id,
        source=source,
        category=category,
        payload=payload,
    )
    return event_id, event.model_dump_json()


def build_ws_uri(ws_url: str, token: str | None) -> str:
    if not token:
        return ws_url
    parsed = urlsplit(ws_url)
    params = [(k, v) for k, v in parse_qsl(parsed.query, keep_blank_values=True) if k != "token"]
    params.append(("token", token))
    return urlunsplit(
        (parsed.scheme, parsed.netloc, parsed.path, urlencode(params), parsed.fragment)
    )


def _read_total_memory_mib() -> float | None:
    try:
        page_size = os.sysconf("SC_PAGE_SIZE")
        phys_pages = os.sysconf("SC_PHYS_PAGES")
        if page_size > 0 and phys_pages > 0:
            return round((page_size * phys_pages) / (1024.0 * 1024.0), 1)
    except (AttributeError, OSError, ValueError):
        return None
    return None


def collect_environment_info() -> dict[str, Any]:
    return {
        "os": f"{platform.system()} {platform.release()} ({platform.machine()})",
        "python_version": platform.python_version(),
        "cpu_count": os.cpu_count() or 1,
        "memory_total_mib": _read_total_memory_mib(),
        "hostname": socket.gethostname(),
        "topology": (
            "Docker Compose (Nginx + Gateway FastAPI + Ingestor + "
            "Mosquitto + TimescaleDB)"
        ),
    }


def _summarize_resources(
    samples: Sequence[ContainerStatSample],
) -> dict[str, dict[str, Any]]:
    grouped: dict[str, list[ContainerStatSample]] = defaultdict(list)
    for sample in samples:
        grouped[sample.container].append(sample)

    summary: dict[str, dict[str, Any]] = {}
    for container in sorted(grouped):
        items = grouped[container]
        cpus = [s.cpu_pct for s in items]
        mems = [s.mem_mib for s in items]
        summary[container] = {
            "samples": len(items),
            "cpu_avg_pct": round(sum(cpus) / len(cpus), 2),
            "cpu_peak_pct": round(max(cpus), 2),
            "mem_avg_mib": round(sum(mems) / len(mems), 2),
            "mem_peak_mib": round(max(mems), 2),
        }
    return summary


def _read_tuning_notes(notes_file: Path | None) -> str:
    if notes_file is None or not notes_file.is_file():
        return (
            "Nenhum arquivo de notas adicionais informado (`--notes-file`). "
            "Verifique as métricas de CPU, memória e drenagem para identificar "
            "eventuais pontos de ajuste em Mosquitto, Ingestor, Gateway ou TimescaleDB."
        )
    content = notes_file.read_text(encoding="utf-8").strip()
    if notes_file.suffix.lower() == ".json":
        try:
            parsed = json.loads(content)
            if isinstance(parsed, dict) and "tuning_notes" in parsed:
                return str(parsed["tuning_notes"])
            return json.dumps(parsed, indent=2, ensure_ascii=False)
        except json.JSONDecodeError:
            return content
    return content


def generate_charts(
    report_data: dict[str, Any],
    output_dir: Path,
) -> dict[str, str]:
    output_dir.mkdir(parents=True, exist_ok=True)
    latency_name = "load_test_latency.png"
    throughput_name = "load_test_throughput.png"
    resources_name = "load_test_resources.png"

    http_series = report_data.get("http", {}).get("series", [])
    ws_series = report_data.get("websocket", {}).get("series", [])
    fig, ax = plt.subplots(figsize=(10, 5))
    if http_series:
        ax.plot(
            [p["elapsed_s"] for p in http_series],
            [p["latency_ms"] for p in http_series],
            label="HTTP API (p95/s)",
            color="#2563eb",
            linewidth=1.8,
        )
    if ws_series:
        ax.plot(
            [p["elapsed_s"] for p in ws_series],
            [p["latency_ms"] for p in ws_series],
            label="MQTT -> WebSocket E2E",
            color="#d97706",
            linewidth=1.5,
            marker="o",
            markersize=3,
        )
    ax.axhline(
        RNF04_HTTP_P95_LIMIT_MS,
        color="#16a34a",
        linestyle="--",
        label=f"Limite RNF04 HTTP ({RNF04_HTTP_P95_LIMIT_MS:.0f} ms)",
    )
    ax.axhline(
        RNF05_WS_P95_LIMIT_MS,
        color="#dc2626",
        linestyle=":",
        label=f"Limite RNF05 WS ({RNF05_WS_P95_LIMIT_MS:.0f} ms)",
    )
    ax.set_title("Latência HTTP Concorrente e Streaming MQTT -> WebSocket")
    ax.set_xlabel("Tempo decorrido (s)")
    ax.set_ylabel("Latência (ms)")
    ax.grid(True, alpha=0.3)
    ax.legend(loc="upper right")
    fig.tight_layout()
    fig.savefig(output_dir / latency_name, dpi=150)
    plt.close(fig)

    mqtt_data = report_data.get("mqtt", {})
    pub_series = mqtt_data.get("published_per_second", [])
    ing_series = mqtt_data.get("ingested_per_second", [])
    target_rate = float(mqtt_data.get("target_rate_msg_per_sec", 50.0))

    fig2, ax2 = plt.subplots(figsize=(10, 5))
    if pub_series:
        ax2.plot(
            [p["second"] for p in pub_series],
            [p["count"] for p in pub_series],
            label="Publicação MQTT (PUBACK/s)",
            color="#2563eb",
            linewidth=1.8,
        )
    if ing_series:
        ax2.plot(
            [p["second"] for p in ing_series],
            [p["count"] for p in ing_series],
            label="Ingestão TimescaleDB (persistidas/s)",
            color="#16a34a",
            linewidth=1.6,
            alpha=0.85,
        )
    ax2.axhline(
        target_rate,
        color="#dc2626",
        linestyle="--",
        label=f"Meta RNF06 ({target_rate:.0f} msg/s)",
    )
    ax2.set_title("Taxa de Publicação MQTT vs. Ingestão TimescaleDB")
    ax2.set_xlabel("Tempo decorrido (s)")
    ax2.set_ylabel("Mensagens / segundo")
    ax2.grid(True, alpha=0.3)
    ax2.legend(loc="lower right")
    fig2.tight_layout()
    fig2.savefig(output_dir / throughput_name, dpi=150)
    plt.close(fig2)

    res_samples = report_data.get("resources", {}).get("samples", [])
    by_container: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for sample in res_samples:
        by_container[sample["container"]].append(sample)

    fig3, (ax_cpu, ax_mem) = plt.subplots(2, 1, figsize=(10, 7), sharex=True)
    for container in sorted(by_container):
        rows = sorted(by_container[container], key=lambda item: item["elapsed_s"])
        xs = [r["elapsed_s"] for r in rows]
        ax_cpu.plot(xs, [r["cpu_pct"] for r in rows], label=container, linewidth=1.6)
        ax_mem.plot(xs, [r["mem_mib"] for r in rows], label=container, linewidth=1.6)

    ax_cpu.set_title("Consumo de CPU por Container durante Carga Sustentada")
    ax_cpu.set_ylabel("CPU (%)")
    ax_cpu.grid(True, alpha=0.3)
    if by_container:
        ax_cpu.legend(loc="upper right")

    ax_mem.set_title("Consumo de Memória por Container durante Carga Sustentada")
    ax_mem.set_xlabel("Tempo decorrido (s)")
    ax_mem.set_ylabel("Memória (MiB)")
    ax_mem.grid(True, alpha=0.3)
    if by_container:
        ax_mem.legend(loc="upper right")

    fig3.tight_layout()
    fig3.savefig(output_dir / resources_name, dpi=150)
    plt.close(fig3)

    return {
        "latency": latency_name,
        "throughput": throughput_name,
        "resources": resources_name,
    }


def _status_label(passed: bool) -> str:
    return "APROVADO" if passed else "REPROVADO"


def render_markdown_report(
    report_data: dict[str, Any],
    chart_files: dict[str, str],
) -> str:
    env = report_data["environment"]
    cfg = report_data["config"]
    sla = report_data["sla"]
    mqtt = report_data["mqtt"]
    audit = report_data["delivery_audit"]
    http = report_data["http"]
    ws = report_data["websocket"]
    resources = report_data["resources"]["summary"]
    notes = report_data.get("tuning_notes") or _read_tuning_notes(None)

    mem_total = (
        f"{env['memory_total_mib']:.1f} MiB"
        if env.get("memory_total_mib") is not None
        else "N/A"
    )
    http_stats = http["stats_ms"]
    ws_stats = ws["stats_ms"]

    lines = [
        "# Relatório de Teste de Carga e Escala — Issue #52",
        "",
        f"- **Run ID:** `{report_data['run_id']}`",
        f"- **Gerado em:** `{report_data['generated_at']}`",
        f"- **Resultado Geral:** **{_status_label(sla['overall_passed'])}**",
        (
            f"- **Parâmetros:** `{cfg['clients']}` clientes MQTT simultâneos, "
            f"`{cfg['rate']:.1f}` msg/s, `{cfg['duration']:.0f}` s, QoS `{cfg['qos']}`"
        ),
        f"- **Broker MQTT:** `{cfg['mqtt_host']}:{cfg['mqtt_port']}` (`{cfg['mqtt_topic']}`)",
        f"- **API HTTP / WebSocket:** `{cfg['api_url']}` / `{cfg['ws_url']}`",
        "",
        "## Ambiente e Topologia",
        "",
        "| Atributo | Valor |",
        "| :--- | :--- |",
        f"| Sistema Operacional | `{env['os']}` |",
        f"| Python | `{env['python_version']}` |",
        f"| CPUs | `{env['cpu_count']}` |",
        f"| Memória Total do Host | `{mem_total}` |",
        f"| Hostname | `{env['hostname']}` |",
        f"| Topologia | {env['topology']} |",
        "",
        "## Resumo de Conformidade com SLAs",
        "",
        "| Requisito | Critério Alvo | Medido | Status |",
        "| :--- | :--- | :--- | :--- |",
        (
            f"| **RNF04** (HTTP concorrente) | p95 <= 500 ms e 0 erros | "
            f"p95 = {http_stats['p95_ms']:.2f} ms, erros = {http['error_count']}/{http['total_requests']} | "
            f"**{_status_label(sla['rnf04_passed'])}** |"
        ),
        (
            f"| **RNF05** (MQTT -> WebSocket E2E) | p95 <= 3000 ms (sondas recebidas > 0) | "
            f"p95 = {ws_stats['p95_ms']:.2f} ms ({ws['probes_received']}/{ws['probes_sent']} sondas) | "
            f"**{_status_label(sla['rnf05_passed'])}** |"
        ),
        (
            f"| **RNF06** (Escala e Throughput) | {mqtt['target_clients']} clientes e >= {mqtt['target_rate_msg_per_sec']:.1f} msg/s | "
            f"{mqtt['peak_connected_clients']} clientes, {mqtt['sustained_rate_msg_per_sec']:.2f} msg/s | "
            f"**{_status_label(sla['rnf06_passed'])}** |"
        ),
        (
            f"| **RNF07** (Confiabilidade e Deduplicação) | 0% perda e 0 duplicatas | "
            f"perda = {audit['lost_messages']} ({audit['loss_rate_pct']:.4f}%), "
            f"duplicatas = {audit['duplicate_messages']} ({audit['duplication_rate_pct']:.4f}%) | "
            f"**{_status_label(sla['rnf07_passed'])}** |"
        ),
        "",
        "## 1. Clientes MQTT, Throughput e Auditoria de Entrega",
        "",
        f"- **Clientes conectados simultaneamente (pico):** {mqtt['peak_connected_clients']} / {mqtt['target_clients']} (erros de conexão: {mqtt['connection_errors']})",
        f"- **Tempo de ramp-up:** {mqtt['ramp_up_seconds']:.2f} s",
        f"- **Duração sustentada efetiva:** {mqtt['actual_duration_seconds']:.2f} s",
        f"- **Taxa sustentada média:** {mqtt['sustained_rate_msg_per_sec']:.2f} msg/s (meta: {mqtt['target_rate_msg_per_sec']:.2f} msg/s)",
        f"- **Mensagens publicadas (PUBACK):** {audit['published_puback']} (erros de publicação: {audit['publish_errors']})",
        f"- **Persistidas no TimescaleDB:** {audit['persisted_total']} total / {audit['persisted_distinct']} distintas",
        f"- **Tempo de drenagem pós-carga:** {mqtt['drain_seconds']:.2f} s",
        f"- **Mensagens perdidas:** {audit['lost_messages']} ({audit['loss_rate_pct']:.4f}%)",
        f"- **Duplicatas persistidas:** {audit['duplicate_messages']} ({audit['duplication_rate_pct']:.4f}%)",
        "",
        "## 2. Leituras HTTP Concorrentes (RNF04)",
        "",
        f"- **Total de requisições:** {http['total_requests']} (concorrência: {http['concurrency']})",
        f"- **Erros (status != 200):** {http['error_count']}",
        "",
        "| Escopo | Req | Erros | min (ms) | p50 (ms) | p95 (ms) | p99 (ms) | max (ms) |",
        "| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
        (
            f"| **Total consolidado** | {http['total_requests']} | {http['error_count']} | "
            f"{http_stats['min_ms']:.2f} | {http_stats['p50_ms']:.2f} | "
            f"{http_stats['p95_ms']:.2f} | {http_stats['p99_ms']:.2f} | "
            f"{http_stats['max_ms']:.2f} |"
        ),
    ]

    for ep, data in http["per_endpoint"].items():
        st = data["stats_ms"]
        lines.append(
            f"| `{ep}` | {data['requests']} | {data['error_count']} | "
            f"{st['min_ms']:.2f} | {st['p50_ms']:.2f} | {st['p95_ms']:.2f} | "
            f"{st['p99_ms']:.2f} | {st['max_ms']:.2f} |"
        )

    lines.extend(
        [
            "",
            "## 3. Latência Ponta a Ponta MQTT -> WebSocket (RNF05)",
            "",
            f"- **Sondas enviadas:** {ws['probes_sent']}",
            f"- **Sondas recebidas via WebSocket:** {ws['probes_received']}",
            "",
            "| Métrica | Valor (ms) |",
            "| :--- | ---: |",
            f"| min | {ws_stats['min_ms']:.2f} |",
            f"| p50 | {ws_stats['p50_ms']:.2f} |",
            f"| p95 | {ws_stats['p95_ms']:.2f} |",
            f"| p99 | {ws_stats['p99_ms']:.2f} |",
            f"| max | {ws_stats['max_ms']:.2f} |",
            f"| média | {ws_stats['mean_ms']:.2f} |",
            "",
            "## 4. Consumo de Recursos por Container",
            "",
            "| Container | Amostras | CPU Média (%) | CPU Pico (%) | Memória Média (MiB) | Memória Pico (MiB) |",
            "| :--- | ---: | ---: | ---: | ---: | ---: |",
        ]
    )

    if resources:
        for container, stats in resources.items():
            lines.append(
                f"| `{container}` | {stats['samples']} | {stats['cpu_avg_pct']:.2f} | "
                f"{stats['cpu_peak_pct']:.2f} | {stats['mem_avg_mib']:.2f} | "
                f"{stats['mem_peak_mib']:.2f} |"
            )
    else:
        lines.append("| _Sem amostras coletadas_ | 0 | 0.00 | 0.00 | 0.00 | 0.00 |")

    lines.extend(
        [
            "",
            "## 5. Evidências Visuais",
            "",
            f"![Latência HTTP e MQTT -> WebSocket]({chart_files['latency']})",
            "",
            f"![Taxa de Publicação vs. Ingestão]({chart_files['throughput']})",
            "",
            f"![Consumo de CPU e Memória por Container]({chart_files['resources']})",
            "",
            "## 6. Gargalos Identificados e Ajustes Aplicados",
            "",
            notes,
            "",
        ]
    )

    return "\n".join(lines)


def write_report_artifacts(
    report_data: dict[str, Any],
    output_dir: Path,
) -> tuple[Path, Path, dict[str, str]]:
    output_dir.mkdir(parents=True, exist_ok=True)
    chart_files = generate_charts(report_data, output_dir)
    json_path = output_dir / "load_test_report.json"
    md_path = output_dir / "load_test_report.md"

    json_path.write_text(
        json.dumps(report_data, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    md_path.write_text(
        render_markdown_report(report_data, chart_files),
        encoding="utf-8",
    )
    return json_path, md_path, chart_files


async def resolve_ws_token(config: LoadTestConfig) -> str | None:
    if config.ws_token:
        return config.ws_token
    if "/api/v1/ws/metrics" not in config.ws_url:
        return None
    async with httpx.AsyncClient(
        base_url=config.api_url,
        timeout=10.0,
        trust_env=False,
    ) as client:
        resp = await client.post(
            "/api/v1/auth/login",
            json={
                "email": config.admin_email,
                "password": config.admin_password,
            },
        )
        resp.raise_for_status()
        return str(resp.json()["access_token"])


async def _sample_docker_stats_once(
    containers: Sequence[str],
    elapsed_s: float,
) -> list[ContainerStatSample]:
    if not containers:
        return []
    try:
        proc = await asyncio.create_subprocess_exec(
            "docker",
            "stats",
            "--no-stream",
            "--format",
            "{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}",
            *containers,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        stdout_bytes, _ = await asyncio.wait_for(proc.communicate(), timeout=10.0)
    except (OSError, TimeoutError):
        return []
    return parse_docker_stats_output(
        stdout_bytes.decode("utf-8", errors="replace"),
        containers=containers,
        elapsed_s=elapsed_s,
    )


async def _docker_stats_loop(
    containers: Sequence[str],
    interval_s: float,
    start_mono: float,
    stop_event: asyncio.Event,
    out_samples: list[ContainerStatSample],
) -> None:
    while not stop_event.is_set():
        elapsed_s = max(0.0, time.monotonic() - start_mono)
        out_samples.extend(await _sample_docker_stats_once(containers, elapsed_s))
        with suppress(TimeoutError):
            await asyncio.wait_for(stop_event.wait(), timeout=interval_s)


async def _http_load_worker_group(
    config: LoadTestConfig,
    start_mono: float,
    stop_event: asyncio.Event,
) -> HttpLoadResult:
    raw_records: list[tuple[float, str, int, float]] = []
    limits = httpx.Limits(
        max_connections=max(20, config.http_concurrency * 2),
        max_keepalive_connections=max(10, config.http_concurrency),
    )

    async with httpx.AsyncClient(
        base_url=config.api_url,
        timeout=10.0,
        trust_env=False,
        limits=limits,
    ) as client:
        async def _worker(worker_idx: int) -> None:
            step = worker_idx
            while not stop_event.is_set():
                endpoint = DEFAULT_HTTP_ENDPOINTS[step % len(DEFAULT_HTTP_ENDPOINTS)]
                step += 1
                t0 = time.perf_counter()
                try:
                    resp = await client.get(endpoint)
                    status = resp.status_code
                except httpx.HTTPError:
                    status = 0
                lat_ms = (time.perf_counter() - t0) * 1000.0
                elapsed_s = max(0.0, time.monotonic() - start_mono)
                raw_records.append((elapsed_s, endpoint, status, lat_ms))
                if config.http_interval > 0:
                    with suppress(TimeoutError):
                        await asyncio.wait_for(
                            stop_event.wait(),
                            timeout=config.http_interval,
                        )

        workers = [
            asyncio.create_task(_worker(i)) for i in range(config.http_concurrency)
        ]
        await asyncio.gather(*workers)

    all_latencies = [lat for _, _, _, lat in raw_records]
    total_errors = sum(1 for _, _, status, _ in raw_records if status != 200)

    per_endpoint: dict[str, EndpointStats] = {}
    for ep in DEFAULT_HTTP_ENDPOINTS:
        ep_rows = [(status, lat) for _, path, status, lat in raw_records if path == ep]
        status_counts = Counter(status for status, _ in ep_rows)
        ep_errors = sum(1 for status, _ in ep_rows if status != 200)
        per_endpoint[ep] = EndpointStats(
            endpoint=ep,
            requests=len(ep_rows),
            error_count=ep_errors,
            status_counts=dict(sorted(status_counts.items())),
            stats=compute_latency_stats([lat for _, lat in ep_rows]),
        )

    bucketed: dict[int, list[float]] = defaultdict(list)
    for elapsed_s, _, _, lat_ms in raw_records:
        bucketed[int(elapsed_s)].append(lat_ms)
    series = [
        {
            "elapsed_s": float(sec),
            "latency_ms": round(percentile(bucketed[sec], 95.0), 3),
        }
        for sec in sorted(bucketed)
    ]

    return HttpLoadResult(
        total_requests=len(raw_records),
        error_count=total_errors,
        concurrency=config.http_concurrency,
        stats=compute_latency_stats(all_latencies),
        per_endpoint=per_endpoint,
        series=series,
    )


async def _ws_probe_listener(
    ws_uri: str,
    pending_probes: dict[str, tuple[float, float]],
    ready_event: asyncio.Event,
    stop_event: asyncio.Event,
    ws_drain_seconds: float = 3.5,
) -> list[dict[str, float]]:
    samples: list[dict[str, float]] = []
    try:
        async with websockets.connect(
            ws_uri,
            proxy=None,
            open_timeout=10.0,
            ping_interval=20.0,
            ping_timeout=20.0,
        ) as ws:
            initial_raw = await asyncio.wait_for(ws.recv(), timeout=10.0)
            initial_frame = json.loads(initial_raw)
            if initial_frame.get("type") != "snapshot":
                logger.warning("Frame inicial WS inesperado: %s", initial_frame.get("type"))
            ready_event.set()

            drain_deadline: float | None = None
            while True:
                if stop_event.is_set():
                    if not pending_probes:
                        break
                    if drain_deadline is None:
                        drain_deadline = time.monotonic() + ws_drain_seconds
                    remaining = drain_deadline - time.monotonic()
                    if remaining <= 0:
                        break
                    recv_timeout = min(0.5, remaining)
                else:
                    recv_timeout = 0.5

                try:
                    raw = await asyncio.wait_for(ws.recv(), timeout=recv_timeout)
                except TimeoutError:
                    continue

                now_mono = time.monotonic()
                frame = json.loads(raw)
                if frame.get("type") != "metrics_update":
                    continue
                checkins = frame.get("data", {}).get("event_checkins", {})
                if not checkins or not pending_probes:
                    continue
                for probe_ref in list(pending_probes):
                    if int(checkins.get(probe_ref, 0)) > 0:
                        sent_mono, elapsed_s = pending_probes.pop(probe_ref)
                        lat_ms = max(0.0, (now_mono - sent_mono) * 1000.0)
                        samples.append(
                            {
                                "elapsed_s": round(elapsed_s, 3),
                                "latency_ms": round(lat_ms, 3),
                            }
                        )
    except (OSError, TimeoutError, websockets.WebSocketException, json.JSONDecodeError) as exc:
        logger.error("Erro no receptor WebSocket (%s): %s", ws_uri, exc)
        ready_event.set()
    return samples


async def _connect_mqtt_pool(
    config: LoadTestConfig,
    run_id: str,
) -> tuple[list[aiomqtt.Client], int, float]:
    t0 = time.monotonic()
    connected: list[aiomqtt.Client] = []
    errors = 0
    prefix = f"dsm-lt-{run_id[:8]}"

    async def _open_one(idx: int) -> aiomqtt.Client:
        client = aiomqtt.Client(
            hostname=config.mqtt_host,
            port=config.mqtt_port,
            username=config.mqtt_user or None,
            password=config.mqtt_password or None,
            identifier=f"{prefix}-{idx:04d}",
            keepalive=60,
            clean_session=True,
            timeout=15.0,
        )
        await client.__aenter__()
        return client

    for start_idx in range(0, config.clients, config.connect_batch_size):
        end_idx = min(config.clients, start_idx + config.connect_batch_size)
        results = await asyncio.gather(
            *(_open_one(idx) for idx in range(start_idx, end_idx)),
            return_exceptions=True,
        )
        for res in results:
            if isinstance(res, aiomqtt.Client):
                connected.append(res)
            else:
                errors += 1
        if end_idx < config.clients and config.connect_batch_delay > 0:
            await asyncio.sleep(config.connect_batch_delay)

    return connected, errors, time.monotonic() - t0


async def _close_mqtt_pool(clients: Sequence[aiomqtt.Client]) -> None:
    batch_size = 100
    for i in range(0, len(clients), batch_size):
        batch = clients[i : i + batch_size]
        await asyncio.gather(
            *(c.__aexit__(None, None, None) for c in batch),
            return_exceptions=True,
        )


async def run_load_phase(
    config: LoadTestConfig,
    run_id: str,
    ws_token: str | None,
) -> tuple[MqttLoadResult, HttpLoadResult, WsLoadResult, list[ContainerStatSample]]:
    connected_clients, conn_errors, ramp_up_s = await _connect_mqtt_pool(config, run_id)
    peak_connected = len(connected_clients)
    if peak_connected == 0:
        raise RuntimeError(
            f"Nenhum cliente MQTT conseguiu conectar em {config.mqtt_host}:{config.mqtt_port}."
        )

    session_ids = [str(uuid4()) for _ in range(peak_connected)]
    pending_probes: dict[str, tuple[float, float]] = {}
    probes_sent = 0
    published_event_ids: list[str] = []
    publish_errors = 0
    published_buckets: Counter[int] = Counter()
    resource_samples: list[ContainerStatSample] = []

    ws_ready = asyncio.Event()
    stop_event = asyncio.Event()
    ws_uri = build_ws_uri(config.ws_url, ws_token)
    ws_task = asyncio.create_task(
        _ws_probe_listener(ws_uri, pending_probes, ws_ready, stop_event)
    )
    await ws_ready.wait()

    sustained_start_mono = time.monotonic()
    start_wall_epoch = time.time()

    http_task = asyncio.create_task(
        _http_load_worker_group(config, sustained_start_mono, stop_event)
    )
    stats_task = asyncio.create_task(
        _docker_stats_loop(
            config.containers,
            config.stats_interval,
            sustained_start_mono,
            stop_event,
            resource_samples,
        )
    )

    scheduler = RateScheduler(config.rate, config.duration, peak_connected)
    publish_sem = asyncio.Semaphore(max(64, int(config.rate * 4)))
    in_flight: set[asyncio.Task[None]] = set()
    next_probe_elapsed = 0.0

    async def _publish_one(
        client: aiomqtt.Client,
        event_id: str,
        payload_bytes: bytes,
        probe_ref: str | None,
        target_elapsed: float,
    ) -> None:
        nonlocal publish_errors
        async with publish_sem:
            if probe_ref is not None:
                pending_probes[probe_ref] = (time.monotonic(), target_elapsed)
            try:
                await client.publish(
                    config.mqtt_topic,
                    payload=payload_bytes,
                    qos=config.qos,
                )
            except (aiomqtt.MqttError, TimeoutError, OSError):
                publish_errors += 1
                if probe_ref is not None:
                    pending_probes.pop(probe_ref, None)
                return
            published_event_ids.append(event_id)
            bucket = int(max(0.0, time.monotonic() - sustained_start_mono))
            published_buckets[bucket] += 1

    try:
        async for seq, target_elapsed, client_idx in scheduler.iter_scheduled():
            probe_ref: str | None = None
            if target_elapsed >= next_probe_elapsed:
                probe_ref = str(uuid4())
                probes_sent += 1
                next_probe_elapsed += config.ws_probe_interval

            event_id, payload_json = build_telemetry_event(
                session_id=session_ids[client_idx],
                run_id=run_id,
                seq=seq,
                probe_ref=probe_ref,
            )
            task = asyncio.create_task(
                _publish_one(
                    connected_clients[client_idx],
                    event_id,
                    payload_json.encode("utf-8"),
                    probe_ref,
                    target_elapsed,
                )
            )
            in_flight.add(task)
            task.add_done_callback(in_flight.discard)

        if in_flight:
            await asyncio.gather(*list(in_flight))
        actual_duration_s = max(0.001, time.monotonic() - sustained_start_mono)
    finally:
        stop_event.set()
        http_result, ws_series, _ = await asyncio.gather(
            http_task,
            ws_task,
            stats_task,
        )
        await _close_mqtt_pool(connected_clients)

    published_per_second = [
        {"second": sec, "count": published_buckets[sec]}
        for sec in sorted(published_buckets)
    ]
    mqtt_result = MqttLoadResult(
        peak_connected_clients=peak_connected,
        connection_errors=conn_errors,
        ramp_up_seconds=round(ramp_up_s, 3),
        actual_duration_seconds=round(actual_duration_s, 3),
        published_event_ids=published_event_ids,
        publish_errors=publish_errors,
        published_per_second=published_per_second,
        start_wall_epoch=start_wall_epoch,
    )
    ws_latencies = [sample["latency_ms"] for sample in ws_series]
    ws_result = WsLoadResult(
        probes_sent=probes_sent,
        probes_received=len(ws_series),
        stats=compute_latency_stats(ws_latencies),
        series=ws_series,
    )
    return mqtt_result, http_result, ws_result, resource_samples


async def audit_timescaledb_delivery(
    *,
    dsn: str,
    event_ids: Sequence[str],
    start_epoch: float,
    drain_timeout: float,
    publish_errors: int = 0,
    poll_interval: float = 0.5,
) -> tuple[DeliveryAudit, list[dict[str, int]], float]:
    expected = len(event_ids)
    if expected == 0:
        return (
            compute_delivery_audit(
                published_puback=0,
                persisted_total=0,
                persisted_distinct=0,
                publish_errors=publish_errors,
            ),
            [],
            0.0,
        )

    event_id_list = list(event_ids)
    conn = await asyncpg.connect(dsn)
    t0 = time.monotonic()
    total = 0
    distinct_count = 0
    try:
        while True:
            row = await conn.fetchrow(
                """
                SELECT COUNT(*)::int AS total,
                       COUNT(DISTINCT event_id)::int AS distinct_count
                FROM telemetry_events
                WHERE event_id = ANY($1::uuid[])
                """,
                event_id_list,
            )
            total = int(row["total"]) if row is not None else 0
            distinct_count = int(row["distinct_count"]) if row is not None else 0
            elapsed = time.monotonic() - t0
            if distinct_count >= expected or elapsed >= drain_timeout:
                drain_seconds = round(elapsed, 3)
                break
            await asyncio.sleep(min(poll_interval, max(0.01, drain_timeout - elapsed)))

        bucket_rows = await conn.fetch(
            """
            SELECT GREATEST(0, FLOOR(EXTRACT(EPOCH FROM created_at) - $2)::int) AS sec,
                   COUNT(*)::int AS cnt
            FROM telemetry_events
            WHERE event_id = ANY($1::uuid[])
            GROUP BY sec
            ORDER BY sec
            """,
            event_id_list,
            float(start_epoch),
        )
        ingested_per_second = [
            {"second": int(r["sec"]), "count": int(r["cnt"])} for r in bucket_rows
        ]
    finally:
        await conn.close()

    audit = compute_delivery_audit(
        published_puback=expected,
        persisted_total=total,
        persisted_distinct=distinct_count,
        publish_errors=publish_errors,
    )
    return audit, ingested_per_second, drain_seconds


def build_report_data(
    *,
    config: LoadTestConfig,
    run_id: str,
    generated_at: datetime,
    mqtt_result: MqttLoadResult,
    delivery_audit: DeliveryAudit,
    ingested_per_second: list[dict[str, int]],
    drain_seconds: float,
    http_result: HttpLoadResult,
    ws_result: WsLoadResult,
    resource_samples: Sequence[ContainerStatSample],
) -> dict[str, Any]:
    sustained_rate = (
        len(mqtt_result.published_event_ids) / mqtt_result.actual_duration_seconds
        if mqtt_result.actual_duration_seconds > 0
        else 0.0
    )

    rnf04_passed = (
        http_result.error_count == 0
        and http_result.stats.count > 0
        and http_result.stats.p95_ms <= RNF04_HTTP_P95_LIMIT_MS
    )
    rnf05_passed = (
        ws_result.stats.count > 0 and ws_result.stats.p95_ms <= RNF05_WS_P95_LIMIT_MS
    )
    rnf06_passed = (
        mqtt_result.peak_connected_clients >= config.clients
        and sustained_rate >= config.rate * THROUGHPUT_TOLERANCE_RATIO
    )
    rnf07_passed = (
        delivery_audit.passed_zero_loss and delivery_audit.passed_zero_duplicates
    )
    overall_passed = rnf04_passed and rnf05_passed and rnf06_passed and rnf07_passed

    return {
        "run_id": run_id,
        "generated_at": generated_at.isoformat(),
        "environment": collect_environment_info(),
        "config": {
            "clients": config.clients,
            "rate": config.rate,
            "duration": config.duration,
            "qos": config.qos,
            "mqtt_host": config.mqtt_host,
            "mqtt_port": config.mqtt_port,
            "mqtt_topic": config.mqtt_topic,
            "api_url": config.api_url,
            "ws_url": config.ws_url,
            "http_concurrency": config.http_concurrency,
            "ws_probe_interval": config.ws_probe_interval,
        },
        "sla": {
            "rnf04_passed": rnf04_passed,
            "rnf05_passed": rnf05_passed,
            "rnf06_passed": rnf06_passed,
            "rnf07_passed": rnf07_passed,
            "overall_passed": overall_passed,
        },
        "mqtt": {
            "target_clients": config.clients,
            "peak_connected_clients": mqtt_result.peak_connected_clients,
            "connection_errors": mqtt_result.connection_errors,
            "ramp_up_seconds": mqtt_result.ramp_up_seconds,
            "actual_duration_seconds": mqtt_result.actual_duration_seconds,
            "target_rate_msg_per_sec": config.rate,
            "sustained_rate_msg_per_sec": round(sustained_rate, 3),
            "published_puback": len(mqtt_result.published_event_ids),
            "publish_errors": mqtt_result.publish_errors,
            "drain_seconds": drain_seconds,
            "published_per_second": mqtt_result.published_per_second,
            "ingested_per_second": ingested_per_second,
        },
        "delivery_audit": asdict(delivery_audit),
        "http": {
            "total_requests": http_result.total_requests,
            "error_count": http_result.error_count,
            "concurrency": http_result.concurrency,
            "stats_ms": asdict(http_result.stats),
            "per_endpoint": {
                ep: {
                    "endpoint": ep_data.endpoint,
                    "requests": ep_data.requests,
                    "error_count": ep_data.error_count,
                    "status_counts": {
                        str(code): count
                        for code, count in ep_data.status_counts.items()
                    },
                    "stats_ms": asdict(ep_data.stats),
                }
                for ep, ep_data in http_result.per_endpoint.items()
            },
            "series": http_result.series,
        },
        "websocket": {
            "probes_sent": ws_result.probes_sent,
            "probes_received": ws_result.probes_received,
            "stats_ms": asdict(ws_result.stats),
            "series": ws_result.series,
        },
        "resources": {
            "samples": [asdict(s) for s in resource_samples],
            "summary": _summarize_resources(resource_samples),
        },
        "tuning_notes": _read_tuning_notes(config.notes_file),
    }


async def execute_load_test(
    config: LoadTestConfig,
    *,
    resolve_token_fn: Callable[[LoadTestConfig], Awaitable[str | None]] = resolve_ws_token,
    run_load_phase_fn: Callable[
        [LoadTestConfig, str, str | None],
        Awaitable[
            tuple[MqttLoadResult, HttpLoadResult, WsLoadResult, list[ContainerStatSample]]
        ],
    ] = run_load_phase,
    audit_db_fn: Callable[
        ...,
        Awaitable[tuple[DeliveryAudit, list[dict[str, int]], float]],
    ] = audit_timescaledb_delivery,
) -> int:
    run_id = uuid4().hex[:12]
    ws_token = await resolve_token_fn(config)
    mqtt_result, http_result, ws_result, resource_samples = await run_load_phase_fn(
        config,
        run_id,
        ws_token,
    )
    delivery_audit, ingested_per_second, drain_seconds = await audit_db_fn(
        dsn=config.dsn,
        event_ids=mqtt_result.published_event_ids,
        start_epoch=mqtt_result.start_wall_epoch,
        drain_timeout=config.drain_timeout,
        publish_errors=mqtt_result.publish_errors,
    )

    report_data = build_report_data(
        config=config,
        run_id=run_id,
        generated_at=datetime.now(UTC),
        mqtt_result=mqtt_result,
        delivery_audit=delivery_audit,
        ingested_per_second=ingested_per_second,
        drain_seconds=drain_seconds,
        http_result=http_result,
        ws_result=ws_result,
        resource_samples=resource_samples,
    )
    json_path, md_path, _ = write_report_artifacts(report_data, config.output_dir)

    sla = report_data["sla"]
    print(f"Relatório JSON salvo em: {json_path}")
    print(f"Relatório Markdown salvo em: {md_path}")
    print(
        f"RNF06 (Escala): {_status_label(sla['rnf06_passed'])} "
        f"[clientes={mqtt_result.peak_connected_clients}/{config.clients}, "
        f"taxa={report_data['mqtt']['sustained_rate_msg_per_sec']:.2f} msg/s]"
    )
    print(
        f"RNF07 (Entrega): {_status_label(sla['rnf07_passed'])} "
        f"[puback={delivery_audit.published_puback}, "
        f"distintas={delivery_audit.persisted_distinct}, "
        f"perdidas={delivery_audit.lost_messages}, "
        f"duplicatas={delivery_audit.duplicate_messages}]"
    )
    print(
        f"RNF04 (HTTP): {_status_label(sla['rnf04_passed'])} "
        f"[p95={http_result.stats.p95_ms:.2f}ms, "
        f"erros={http_result.error_count}/{http_result.total_requests}]"
    )
    print(
        f"RNF05 (WS E2E): {_status_label(sla['rnf05_passed'])} "
        f"[p95={ws_result.stats.p95_ms:.2f}ms, "
        f"sondas={ws_result.probes_received}/{ws_result.probes_sent}]"
    )
    return 0 if sla["overall_passed"] else 1


def main(argv: list[str] | None = None) -> int:
    try:
        config = parse_args(argv)
    except ValueError as exc:
        print(f"Erro nos argumentos do teste de carga: {exc}", file=sys.stderr)
        return 2

    try:
        return asyncio.run(execute_load_test(config))
    except (
        ValueError,
        httpx.HTTPError,
        aiomqtt.MqttError,
        asyncpg.PostgresError,
        websockets.WebSocketException,
        OSError,
        TimeoutError,
        RuntimeError,
    ) as exc:
        print(f"Falha ao executar teste de carga distribuída: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    logging.getLogger("httpx").setLevel(logging.WARNING)
    logging.getLogger("httpcore").setLevel(logging.WARNING)
    raise SystemExit(main())
