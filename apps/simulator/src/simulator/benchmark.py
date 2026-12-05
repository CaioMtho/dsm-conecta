import argparse
import json
import math
import os
import random
import subprocess
import threading
import time
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import matplotlib
import psycopg
from schemas import EventCategory, EventSource

matplotlib.use("Agg")
import matplotlib.pyplot as plt

SCREENS = ("home", "mapa_estandes", "agenda", "palestrantes", "sobre")
ZONES = ("estande_a", "estande_b", "entrada_principal", "auditorio")
RNF08_THRESHOLD_SECONDS = 2.0


@dataclass(frozen=True)
class BenchmarkConfig:
    dsn: str
    rows: int
    batch_size: int
    iterations: int
    seed: int
    clear: bool
    skip_load: bool
    keep_control_table: bool
    output_dir: Path
    container_name: str


@dataclass(frozen=True)
class QueryStats:
    name: str
    description: str
    hypertable_latencies_ms: list[float]
    control_latencies_ms: list[float]
    hypertable_p50_ms: float
    hypertable_p95_ms: float
    hypertable_p99_ms: float
    control_p50_ms: float
    control_p95_ms: float
    control_p99_ms: float
    hypertable_cpu_pct: float | None
    control_cpu_pct: float | None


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
        return explicit_url
    user = os.getenv("POSTGRES_USER", "dsm_user")
    password = os.getenv("POSTGRES_PASSWORD", "dsm_password")
    host = os.getenv("POSTGRES_HOST", "localhost")
    port = os.getenv("POSTGRES_PORT", "5432")
    db = os.getenv("POSTGRES_DB", "dsm_conecta")
    return f"postgresql://{user}:{password}@{host}:{port}/{db}"


def parse_args(argv: list[str] | None = None) -> BenchmarkConfig:
    load_dotenv_file()
    parser = argparse.ArgumentParser(
        description="Gerador de carga sintética e benchmark comparativo TimescaleDB"
    )
    parser.add_argument("--rows", type=int, default=1_000_000)
    parser.add_argument("--batch-size", type=int, default=25_000)
    parser.add_argument("--iterations", type=int, default=25)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--clear", action="store_true")
    parser.add_argument("--skip-load", action="store_true")
    parser.add_argument("--keep-control-table", action="store_true")
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("docs/benchmarks"),
    )
    parser.add_argument("--container-name", default="dsm_db")

    args = parser.parse_args(argv)
    if args.rows <= 0:
        raise ValueError("--rows deve ser maior que zero.")
    if args.batch_size <= 0:
        raise ValueError("--batch-size deve ser maior que zero.")
    if args.iterations <= 0:
        raise ValueError("--iterations deve ser maior que zero.")

    return BenchmarkConfig(
        dsn=build_dsn(),
        rows=args.rows,
        batch_size=args.batch_size,
        iterations=args.iterations,
        seed=args.seed,
        clear=args.clear,
        skip_load=args.skip_load,
        keep_control_table=args.keep_control_table,
        output_dir=args.output_dir,
        container_name=args.container_name,
    )


def create_session_pool(rng: random.Random, count: int = 15_000) -> list[str]:
    return [str(uuid.UUID(int=rng.getrandbits(128), version=4)) for _ in range(count)]


def generate_event_row(
    rng: random.Random,
    now: datetime,
    sessions: list[str],
) -> tuple[str, datetime, str, str, str, str]:
    # Distribuição em 30 dias garante chunks > 14 dias elegíveis para compressão
    delta_seconds = rng.randint(0, 30 * 24 * 3600)
    ts = now - timedelta(seconds=delta_seconds)
    event_id = str(uuid.UUID(int=rng.getrandbits(128), version=4))
    session_id = rng.choice(sessions)

    categories = [
        EventCategory.INTERACAO_TELA,
        EventCategory.PRESENCA_EVENTO,
        EventCategory.CONTAGEM_ESTANDE,
        EventCategory.LEITURA_SENSOR,
        EventCategory.QUESTIONARIO_VOCACIONAL,
    ]
    category = rng.choices(categories, weights=[0.40, 0.20, 0.20, 0.12, 0.08])[0]

    if category in (EventCategory.CONTAGEM_ESTANDE, EventCategory.LEITURA_SENSOR):
        source = EventSource.SENSOR_SIMULATOR
        payload_dict: dict[str, Any] = {
            "visitor_count": rng.randint(0, 15),
            "zone": rng.choice(ZONES),
        }
    else:
        source = rng.choice(
            [EventSource.APP_MOBILE, EventSource.APP_WEB, EventSource.APP_DESKTOP]
        )
        payload_dict = {
            "screen_name": rng.choice(SCREENS),
            "duration_seconds": round(rng.uniform(0.5, 12.0), 2),
        }

    return (
        event_id,
        ts,
        session_id,
        source.value,
        category.value,
        json.dumps(payload_dict, separators=(",", ":")),
    )


def setup_control_table(conn: psycopg.Connection) -> None:
    with conn.cursor() as cur:
        cur.execute("DROP TABLE IF EXISTS telemetry_events_control;")
        cur.execute("""
            CREATE TABLE telemetry_events_control (
                event_id   UUID        NOT NULL,
                timestamp  TIMESTAMPTZ NOT NULL,
                session_id UUID        NOT NULL,
                source     VARCHAR(32) NOT NULL,
                category   VARCHAR(64) NOT NULL,
                payload    JSONB       NOT NULL DEFAULT '{}'::jsonb,
                created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
                CONSTRAINT telemetry_events_control_pkey PRIMARY KEY (event_id, timestamp)
            );
        """)
        cur.execute("""
            CREATE INDEX idx_control_timestamp_category
                ON telemetry_events_control (timestamp DESC, category);
        """)
        cur.execute("""
            CREATE INDEX idx_control_session_timestamp
                ON telemetry_events_control (session_id, timestamp DESC);
        """)
    conn.commit()


def prepare_hypertable(conn: psycopg.Connection, clear: bool) -> None:
    with conn.cursor() as cur:
        if clear:
            cur.execute("TRUNCATE TABLE telemetry_events;")
        else:
            # Descomprime chunks existentes antes de novo COPY para evitar erro em dados > 14d
            cur.execute("""
                SELECT decompress_chunk(i, if_compressed => true)
                FROM show_chunks('telemetry_events') i;
            """)
    conn.commit()


def load_tables(
    conn: psycopg.Connection,
    config: BenchmarkConfig,
    now: datetime,
) -> tuple[float, float]:
    prepare_hypertable(conn, config.clear)
    setup_control_table(conn)

    rng = random.Random(config.seed)
    sessions = create_session_pool(rng)
    total_batches = math.ceil(config.rows / config.batch_size)

    hyper_copy = """
        COPY telemetry_events (event_id, timestamp, session_id, source, category, payload)
        FROM STDIN
    """
    control_copy = """
        COPY telemetry_events_control (event_id, timestamp, session_id, source, category, payload)
        FROM STDIN
    """

    hyper_elapsed = 0.0
    control_elapsed = 0.0
    remaining = config.rows

    for batch_idx in range(total_batches):
        current_batch = min(config.batch_size, remaining)
        remaining -= current_batch
        rows_batch = [generate_event_row(rng, now, sessions) for _ in range(current_batch)]

        t0 = time.perf_counter()
        with conn.cursor() as cur, cur.copy(hyper_copy) as copy:
            for row in rows_batch:
                copy.write_row(row)
        conn.commit()
        hyper_elapsed += time.perf_counter() - t0

        t1 = time.perf_counter()
        with conn.cursor() as cur, cur.copy(control_copy) as copy:
            for row in rows_batch:
                copy.write_row(row)
        conn.commit()
        control_elapsed += time.perf_counter() - t1

        print(f"Lote {batch_idx + 1}/{total_batches} ({current_batch:,} linhas) inserido.")

    with conn.cursor() as cur:
        cur.execute("ANALYZE telemetry_events;")
        cur.execute("ANALYZE telemetry_events_control;")
        cur.execute("""
            SELECT i::text
            FROM show_chunks('telemetry_events', older_than => INTERVAL '14 days') i;
        """)
        chunks = [row[0] for row in cur.fetchall()]
    conn.commit()

    for chunk in chunks:
        with conn.cursor() as cur:
            cur.execute("SET work_mem = '8MB';")
            cur.execute("SELECT compress_chunk(%s::regclass, if_not_compressed => true);", (chunk,))
        conn.commit()


    return hyper_elapsed, control_elapsed


def percentile(values: list[float], pct: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    idx = (len(ordered) - 1) * (pct / 100.0)
    lower = math.floor(idx)
    upper = math.ceil(idx)
    if lower == upper:
        return ordered[lower]
    return ordered[lower] + (ordered[upper] - ordered[lower]) * (idx - lower)


def sample_container_cpu(container_name: str) -> float | None:
    try:
        result = subprocess.run(
            [
                "docker",
                "stats",
                "--no-stream",
                "--format",
                "{{.CPUPerc}}",
                container_name,
            ],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
        raw = result.stdout.strip().rstrip("%")
        return float(raw) if raw else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def build_queries(now: datetime) -> list[tuple[str, str, str]]:
    start_7d = (now - timedelta(days=7)).isoformat()
    start_25d = (now - timedelta(days=25)).isoformat()
    end_ts = now.isoformat()

    return [
        (
            "Q1_janela_temporal_7d",
            "Agregação horária de visitantes na última semana (chunks descomprimidos)",
            f"""
            SELECT date_trunc('hour', timestamp) AS bucket,
                   SUM((payload->>'visitor_count')::int) AS total_visitantes
            FROM {{table}}
            WHERE category = 'contagem_estande'
              AND timestamp BETWEEN '{start_7d}' AND '{end_ts}'
            GROUP BY bucket
            ORDER BY bucket DESC;
            """,
        ),
        (
            "Q2_ranking_telas_25d",
            "Ranking de telas mais acessadas em 25 dias (inclui chunks comprimidos)",
            f"""
            SELECT payload->>'screen_name' AS screen,
                   COUNT(*) AS views,
                   AVG((payload->>'duration_seconds')::numeric) AS avg_duration_s
            FROM {{table}}
            WHERE category = 'interacao_tela'
              AND timestamp BETWEEN '{start_25d}' AND '{end_ts}'
            GROUP BY screen
            ORDER BY views DESC;
            """,
        ),
                (
            "Q3_sessoes_unicas_7d",
            "Contagem de sessões únicas por origem na última semana (chunks ativos)",
            f"""
            SELECT source,
                   COUNT(DISTINCT session_id) AS unique_sessions
            FROM {{table}}
            WHERE timestamp BETWEEN '{start_7d}' AND '{end_ts}'
            GROUP BY source
            ORDER BY unique_sessions DESC;
            """,
        ),

    ]


def measure_table_query(
    conn: psycopg.Connection,
    sql: str,
    iterations: int,
    container_name: str,
) -> tuple[list[float], float | None]:
    latencies_ms: list[float] = []
    cpu_samples: list[float] = []
    stop_sampling = threading.Event()

    def _poll_cpu() -> None:
        while not stop_sampling.is_set():
            cpu = sample_container_cpu(container_name)
            if cpu is not None:
                cpu_samples.append(cpu)
            stop_sampling.wait(0.2)

    with conn.cursor() as cur:
        cur.execute(sql)
        cur.fetchall()

        sampler = threading.Thread(target=_poll_cpu, daemon=True)
        sampler.start()
        try:
            for _ in range(iterations):
                t0 = time.perf_counter()
                cur.execute(sql)
                cur.fetchall()
                latencies_ms.append((time.perf_counter() - t0) * 1000.0)
        finally:
            stop_sampling.set()
            sampler.join(timeout=6.0)

    avg_cpu = sum(cpu_samples) / len(cpu_samples) if cpu_samples else None
    return latencies_ms, avg_cpu



def collect_disk_metrics(conn: psycopg.Connection) -> dict[str, int]:
    with conn.cursor() as cur:
        cur.execute("""
            SELECT total_bytes, table_bytes, index_bytes
            FROM hypertable_detailed_size('telemetry_events');
        """)
        h_total, h_table, h_index = cur.fetchone()
        cur.execute("""
            SELECT pg_total_relation_size('telemetry_events_control'),
                   pg_relation_size('telemetry_events_control'),
                   pg_indexes_size('telemetry_events_control');
        """)
        c_total, c_table, c_index = cur.fetchone()
    return {
        "hypertable_total_bytes": int(h_total or 0),
        "hypertable_table_bytes": int(h_table or 0),
        "hypertable_index_bytes": int(h_index or 0),
        "control_total_bytes": int(c_total or 0),
        "control_table_bytes": int(c_table or 0),
        "control_index_bytes": int(c_index or 0),
    }


def evaluate_index_plans(conn: psycopg.Connection, now: datetime) -> dict[str, str]:
    start_25d = (now - timedelta(days=25)).isoformat()
    end_ts = now.isoformat()
    probe_sql = f"""
        EXPLAIN (ANALYZE, BUFFERS)
        SELECT COUNT(*)
        FROM telemetry_events
        WHERE category = 'questionario_vocacional'
          AND timestamp BETWEEN '{start_25d}' AND '{end_ts}';
    """
    plans: dict[str, str] = {}
    with conn.cursor() as cur:
        cur.execute(probe_sql)
        plans["timestamp_desc_category"] = "\n".join(r[0] for r in cur.fetchall())
        cur.execute("""
            CREATE INDEX IF NOT EXISTS idx_bench_category_timestamp
            ON telemetry_events (category, timestamp DESC);
        """)
        cur.execute("ANALYZE telemetry_events;")
        cur.execute(probe_sql)
        plans["category_timestamp_desc"] = "\n".join(r[0] for r in cur.fetchall())
        cur.execute("DROP INDEX IF EXISTS idx_bench_category_timestamp;")
    conn.commit()
    return plans


def generate_charts(
    stats_list: list[QueryStats],
    disk: dict[str, int],
    output_dir: Path,
) -> tuple[Path, Path]:
    output_dir.mkdir(parents=True, exist_ok=True)
    latency_chart = output_dir / "latencia_comparativa.png"
    disk_chart = output_dir / "armazenamento_comparativo.png"
    labels = [s.name for s in stats_list]
    x = range(len(labels))
    width = 0.35

    fig, ax = plt.subplots(figsize=(9, 5))
    ax.bar(
        [i - width / 2 for i in x],
        [s.hypertable_p95_ms for s in stats_list],
        width,
        label="TimescaleDB Hypertable (p95)",
        color="#2563eb",
    )
    ax.bar(
        [i + width / 2 for i in x],
        [s.control_p95_ms for s in stats_list],
        width,
        label="PostgreSQL Plano Controle (p95)",
        color="#dc2626",
    )
    ax.axhline(
        RNF08_THRESHOLD_SECONDS * 1000,
        color="#16a34a",
        linestyle="--",
        label="Meta RNF08 (2000 ms)",
    )
    ax.set_ylabel("Latência p95 (ms)")
    ax.set_title("Comparativo de Latência Analítica (1M registros)")
    ax.set_xticks(list(x))
    ax.set_xticklabels(labels)
    ax.legend()
    fig.tight_layout()
    fig.savefig(latency_chart, dpi=150)
    plt.close(fig)

    fig2, ax2 = plt.subplots(figsize=(7, 4.5))
    mb_factor = 1024 * 1024
    categories = ["Hypertable (Comprimida >14d)", "Tabela Plana Controle"]
    totals_mb = [
        disk["hypertable_total_bytes"] / mb_factor,
        disk["control_total_bytes"] / mb_factor,
    ]
    bars = ax2.bar(categories, totals_mb, color=["#2563eb", "#64748b"], width=0.5)
    ax2.set_ylabel("Tamanho Total em Disco (MB)")
    ax2.set_title("Consumo de Armazenamento em Disco")
    for bar, val in zip(bars, totals_mb, strict=True):
        ax2.text(
            bar.get_x() + bar.get_width() / 2,
            val,
            f"{val:.1f} MB",
            ha="center",
            va="bottom",
        )
    fig2.tight_layout()
    fig2.savefig(disk_chart, dpi=150)
    plt.close(fig2)

    return latency_chart, disk_chart


def render_report(
    config: BenchmarkConfig,
    hyper_load_s: float,
    control_load_s: float,
    stats_list: list[QueryStats],
    disk: dict[str, int],
    plans: dict[str, str],
) -> str:
    mb = 1024 * 1024
    h_mb = disk["hypertable_total_bytes"] / mb
    c_mb = disk["control_total_bytes"] / mb
    savings_pct = ((c_mb - h_mb) / c_mb * 100.0) if c_mb > 0 else 0.0
    rnf08_ok = all(
        s.hypertable_p95_ms < RNF08_THRESHOLD_SECONDS * 1000 for s in stats_list
    )

    lines = [
        "# Relatório de Benchmark Comparativo — Iteração 3 (Issue #24)",
        "",
        f"- Massa de dados: {config.rows:,} registros (janela de 30 dias)",
        f"- Iterações por consulta: {config.iterations}",
        f"- Tempo de ingestão (Hypertable): {hyper_load_s:.2f} s",
        f"- Tempo de ingestão (Tabela Controle): {control_load_s:.2f} s",
        f"- Status RNF08 (< 2.0s na Hypertable): {'APROVADO' if rnf08_ok else 'REPROVADO'}",
        "",
        "## 1. Latência Analítica e Uso de CPU",
        "",
        "| Query | Abordagem | p50 (ms) | p95 (ms) | p99 (ms) | CPU Média (%) |",
        "| :--- | :--- | ---: | ---: | ---: | ---: |",
    ]

    for s in stats_list:
        h_cpu = f"{s.hypertable_cpu_pct:.1f}%" if s.hypertable_cpu_pct is not None else "N/A"
        c_cpu = f"{s.control_cpu_pct:.1f}%" if s.control_cpu_pct is not None else "N/A"
        lines.append(
            f"| `{s.name}` | TimescaleDB Hypertable | {s.hypertable_p50_ms:.2f} | "
            f"{s.hypertable_p95_ms:.2f} | {s.hypertable_p99_ms:.2f} | {h_cpu} |"
        )
        lines.append(
            f"| `{s.name}` | PostgreSQL Plano Controle | {s.control_p50_ms:.2f} | "
            f"{s.control_p95_ms:.2f} | {s.control_p99_ms:.2f} | {c_cpu} |"
        )

    lines.extend(
        [
            "",
            "## 2. Uso de Disco e Política de Compressão (14 dias)",
            "",
            (
                f"- **Hypertable (`telemetry_events`):** {h_mb:.2f} MB "
                f"(Dados: {disk['hypertable_table_bytes'] / mb:.2f} MB | "
                f"Índices: {disk['hypertable_index_bytes'] / mb:.2f} MB)"
            ),
            (
                f"- **Tabela Controle (`telemetry_events_control`):** {c_mb:.2f} MB "
                f"(Dados: {disk['control_table_bytes'] / mb:.2f} MB | "
                f"Índices: {disk['control_index_bytes'] / mb:.2f} MB)"
            ),
            f"- **Redução total de armazenamento:** {savings_pct:.1f}%",
            "",
            "### Justificativa da Política de Compressão de 14 Dias",
            "",
            (
                "Embora o Documento de Visão (§6.4) mencione compressão após 30 dias, a "
                "política foi ajustada para **14 dias** (PR #30 / Issue #21) devido à "
                "restrição de memória da instância alvo (VM de 1 GB RAM / container DB "
                "limitado a 256 MB). Com chunks de 7 dias, manter apenas os 2 chunks mais "
                "recentes descomprimidos reduz o working set em memória sem penalizar "
                "consultas operacionais da última semana."
            ),
            "",
            "## 3. Análise de Índices (`EXPLAIN ANALYZE`)",
            "",
            "### Índice Atual: `(timestamp DESC, category)`",
            "```text",
            plans["timestamp_desc_category"],
            "```",
            "",
            "### Índice Alternativo (§6.4): `(category, timestamp DESC)`",
            "```text",
            plans["category_timestamp_desc"],
            "```",
            "",
            "## 4. Evidências Visuais",
            "",
            "![Comparativo de Latência](latencia_comparativa.png)",
            "",
            "![Consumo de Armazenamento em Disco](armazenamento_comparativo.png)",
            "",
        ]
    )

    return "\n".join(lines)



def run_benchmark(config: BenchmarkConfig) -> int:
    now = datetime.now(UTC)
    with psycopg.connect(config.dsn) as conn:
        if config.skip_load:
            hyper_load_s, control_load_s = 0.0, 0.0
        else:
            hyper_load_s, control_load_s = load_tables(conn, config, now)

        stats_list: list[QueryStats] = []
        for name, desc, template in build_queries(now):
            h_sql = template.format(table="telemetry_events")
            c_sql = template.format(table="telemetry_events_control")
            h_lat, h_cpu = measure_table_query(
                conn, h_sql, config.iterations, config.container_name
            )
            c_lat, c_cpu = measure_table_query(
                conn, c_sql, config.iterations, config.container_name
            )
            stats_list.append(
                QueryStats(
                    name=name,
                    description=desc,
                    hypertable_latencies_ms=h_lat,
                    control_latencies_ms=c_lat,
                    hypertable_p50_ms=percentile(h_lat, 50),
                    hypertable_p95_ms=percentile(h_lat, 95),
                    hypertable_p99_ms=percentile(h_lat, 99),
                    control_p50_ms=percentile(c_lat, 50),
                    control_p95_ms=percentile(c_lat, 95),
                    control_p99_ms=percentile(c_lat, 99),
                    hypertable_cpu_pct=h_cpu,
                    control_cpu_pct=c_cpu,
                )
            )

        disk = collect_disk_metrics(conn)
        plans = evaluate_index_plans(conn, now)

        if not config.keep_control_table:
            with conn.cursor() as cur:
                cur.execute("DROP TABLE IF EXISTS telemetry_events_control;")
            conn.commit()

    generate_charts(stats_list, disk, config.output_dir)
    report_md = render_report(
        config, hyper_load_s, control_load_s, stats_list, disk, plans
    )
    report_path = config.output_dir / "relatorio_benchmark_iteracao3.md"
    report_path.write_text(report_md, encoding="utf-8")
    print(f"Relatório gerado em: {report_path}")

    rnf08_ok = all(
        s.hypertable_p95_ms < RNF08_THRESHOLD_SECONDS * 1000 for s in stats_list
    )
    return 0 if rnf08_ok else 1


def main(argv: list[str] | None = None) -> int:
    config = parse_args(argv)
    return run_benchmark(config)


if __name__ == "__main__":
    raise SystemExit(main())


