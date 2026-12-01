import csv
import io
import os
import random
import statistics
import subprocess
import time
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import matplotlib.pyplot as plt
import psycopg

# Lê as variáveis do ambiente/.env com os mesmos padrões do docker-compose
POSTGRES_USER = os.getenv("POSTGRES_USER", "dsm_user")
POSTGRES_PASSWORD = os.getenv("POSTGRES_PASSWORD", "dsm_password")
POSTGRES_DB = os.getenv("POSTGRES_DB", "dsm_conecta")
POSTGRES_HOST = os.getenv("POSTGRES_HOST", "localhost")
POSTGRES_PORT = os.getenv("POSTGRES_PORT", "5432")

DB_DSN = os.getenv(
    "DATABASE_URL",
    f"postgresql://{POSTGRES_USER}:{POSTGRES_PASSWORD}@{POSTGRES_HOST}:{POSTGRES_PORT}/{POSTGRES_DB}",
)
TOTAL_ROWS = 1_000_000
BATCH_SIZE = 100_000
ITERATIONS = 25
CLEAR_EXISTING_DATA = False  # Mude para True se quiser limpar a tabela antes


def generate_batch_csv(batch_size: int, now: datetime) -> io.StringIO:
    buf = io.StringIO()
    writer = csv.writer(buf)

    categories = ["navigation", "session", "sensor_visitor", "interaction"]
    sources = ["totem_principal", "totem_estande", "sensor_entrada", "web_app"]
    screens = ["home", "mapa_estandes", "agenda", "palestrantes", "sobre"]
    sessions = [str(uuid.uuid4()) for _ in range(15_000)]

    for _ in range(batch_size):
        # Distribuição ao longo de 30 dias (eventos > 14 dias ativam compressão)
        delta_seconds = random.randint(0, 30 * 24 * 3600)
        ts = (now - timedelta(seconds=delta_seconds)).isoformat()
        event_id = str(uuid.uuid4())
        session_id = random.choice(sessions)
        category = random.choices(categories, weights=[0.45, 0.25, 0.20, 0.10])[0]
        source = random.choice(sources)

        if category == "sensor_visitor":
            visitors = random.randint(1, 15)
            payload = f'{{"visitors_detected": {visitors}, "zone": "estande_a"}}'
        else:
            screen = random.choice(screens)
            duration_ms = random.randint(500, 12000)
            payload = f'{{"screen": "{screen}", "duration_ms": {duration_ms}}}'

        writer.writerow([event_id, ts, session_id, source, category, payload])

    buf.seek(0)
    return buf


def insert_telemetry_events(conn: psycopg.Connection):
    if CLEAR_EXISTING_DATA:
        print("Limpando registros existentes em telemetry_events...")
        with conn.cursor() as cur:
            cur.execute("TRUNCATE TABLE telemetry_events;")
        conn.commit()

    now = datetime.now(timezone.utc)
    copy_sql = """
        COPY telemetry_events (event_id, timestamp, session_id, source, category, payload)
        FROM STDIN WITH (FORMAT csv)
    """

    print(f"Inserindo {TOTAL_ROWS:,} registros em lotes de {BATCH_SIZE:,}...")
    t_start = time.perf_counter()

    for batch_idx in range(TOTAL_ROWS // BATCH_SIZE):
        csv_buf = generate_batch_csv(BATCH_SIZE, now)
        with conn.cursor() as cur:
            with cur.copy(copy_sql) as copy:
                copy.write(csv_buf.getvalue())
        conn.commit()
        print(f"  Lote {batch_idx + 1}/{TOTAL_ROWS // BATCH_SIZE} concluído.")

    print("Atualizando estatísticas e comprimindo chunks com mais de 14 dias...")
    with conn.cursor() as cur:
        cur.execute("ANALYZE telemetry_events;")
        cur.execute("""
            SELECT compress_chunk(i, if_not_compressed => true)
            FROM show_chunks('telemetry_events', older_than => INTERVAL '14 days') i;
        """)
    conn.commit()

    print(f"Carga concluída com sucesso em {time.perf_counter() - t_start:.2f}s.")


if __name__ == "__main__":
    with psycopg.connect(DB_DSN) as conn:
        insert_telemetry_events(conn)
