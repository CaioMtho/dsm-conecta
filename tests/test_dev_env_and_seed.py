import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import pytest
import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent
DOCKER_DIR = REPO_ROOT / "deployments" / "docker"
SEED_DEV_SQL = DOCKER_DIR / "seed-dev.sql"
SEED_CONTENT_SQL = DOCKER_DIR / "seed-content.sql"
RELOAD_INGESTOR_SCRIPT = DOCKER_DIR / "reload-ingestor.py"
DEV_COMPOSE_FILE = REPO_ROOT / "deployments" / "docker-compose.dev.yml"
PROD_COMPOSE_FILE = REPO_ROOT / "deployments" / "docker-compose.yml"
MAKEFILE_PATH = REPO_ROOT / "Makefile"
CLIENT_DIR = REPO_ROOT / "apps" / "client"

DB_CONTAINER = os.getenv("DB_CONTAINER", "dsm_db")
PSQL = (
    'psql -X -q -t -A -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
)


def _load_reloader_module():
    assert RELOAD_INGESTOR_SCRIPT.exists(), "reload-ingestor.py não encontrado"
    spec = importlib.util.spec_from_file_location(
        "reload_ingestor", RELOAD_INGESTOR_SCRIPT
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules["reload_ingestor"] = module
    spec.loader.exec_module(module)
    return module


def _sql_without_comments(path: Path) -> str:
    return re.sub(r"--[^\n]*", "", path.read_text(encoding="utf-8"))


def _is_db_ready() -> bool:
    if shutil.which("docker") is None:
        return False
    try:
        result = subprocess.run(
            ["docker", "exec", DB_CONTAINER, "pg_isready", "-q"],
            capture_output=True,
            check=False,
            timeout=10,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return result.returncode == 0


def _psql(sql: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["docker", "exec", "-i", DB_CONTAINER, "sh", "-c", PSQL],
        input=sql,
        capture_output=True,
        check=False,
        text=True,
        encoding="utf-8",
        timeout=60,
    )


def _query(sql: str) -> list[str]:
    result = _psql(sql)
    assert result.returncode == 0, result.stderr
    return [line for line in result.stdout.splitlines() if line]


requires_db = pytest.mark.skipif(
    not _is_db_ready(),
    reason=(
        f"Container {DB_CONTAINER} não está em execução "
        "(inicie com docker compose up -d db)"
    ),
)


def test_ingestor_hot_reload_configured_only_in_dev_compose():
    dev_compose = yaml.safe_load(DEV_COMPOSE_FILE.read_text(encoding="utf-8"))
    prod_compose = yaml.safe_load(PROD_COMPOSE_FILE.read_text(encoding="utf-8"))

    ingestor_dev = dev_compose["services"]["ingestor"]
    assert "../apps/ingestor:/app/apps/ingestor" in ingestor_dev["volumes"]
    assert "../packages:/app/packages" in ingestor_dev["volumes"]
    assert any("reload-ingestor.py" in vol for vol in ingestor_dev["volumes"])
    assert "command" in ingestor_dev
    assert any("reload-ingestor.py" in part for part in ingestor_dev["command"])

    ingestor_prod = prod_compose["services"]["ingestor"]
    assert "command" not in ingestor_prod
    assert "volumes" not in ingestor_prod

    if shutil.which("docker"):
        result = subprocess.run(
            [
                "docker",
                "compose",
                "-f",
                str(PROD_COMPOSE_FILE),
                "-f",
                str(DEV_COMPOSE_FILE),
                "config",
                "-q",
            ],
            capture_output=True,
            text=True,
            check=False,
            timeout=30,
        )
        assert result.returncode == 0, result.stderr


def test_reload_ingestor_snapshot_detects_py_changes_and_ignores_cache(tmp_path: Path):
    mod = _load_reloader_module()

    src_dir = tmp_path / "src"
    pycache_dir = src_dir / "__pycache__"
    src_dir.mkdir()
    pycache_dir.mkdir()

    py_file = src_dir / "worker.py"
    py_file.write_text("VALUE = 1\n", encoding="utf-8")
    (pycache_dir / "worker.cpython-312.pyc").write_bytes(b"pyc")

    snap_initial = mod.capture_snapshot([src_dir])
    assert py_file in snap_initial
    assert all("__pycache__" not in str(path) for path in snap_initial)

    py_file.write_text("VALUE = 22\n", encoding="utf-8")
    stat = py_file.stat()
    os.utime(py_file, ns=(stat.st_atime_ns, stat.st_mtime_ns + 1_000_000))
    snap_modified = mod.capture_snapshot([src_dir])
    assert snap_modified != snap_initial

    new_file = src_dir / "extra.py"
    new_file.write_text("X = 1\n", encoding="utf-8")
    snap_added = mod.capture_snapshot([src_dir])
    assert new_file in snap_added
    assert snap_added != snap_modified


def test_reload_ingestor_restarts_subprocess_on_change_and_stops_cleanly(
    tmp_path: Path,
):
    mod = _load_reloader_module()
    watch_file = tmp_path / "app.py"
    watch_file.write_text("v = 1\n", encoding="utf-8")

    class FakeProcess:
        def __init__(self, pid: int) -> None:
            self.pid = pid
            self.terminated = False
            self.killed = False
            self.returncode: int | None = None

        def poll(self) -> int | None:
            return self.returncode

        def terminate(self) -> None:
            self.terminated = True
            self.returncode = 0

        def wait(self, timeout: float | None = None) -> int:
            if self.returncode is None:
                self.returncode = 0
            return self.returncode

        def kill(self) -> None:
            self.killed = True
            self.returncode = -9

    spawned: list[FakeProcess] = []

    def fake_popen(cmd: list[str]) -> FakeProcess:
        proc = FakeProcess(len(spawned) + 1)
        spawned.append(proc)
        return proc

    ticks = 0

    def fake_sleep(seconds: float) -> None:
        nonlocal ticks
        ticks += 1
        if ticks == 1:
            watch_file.write_text("v = 200\n", encoding="utf-8")
            stat = watch_file.stat()
            os.utime(watch_file, ns=(stat.st_atime_ns, stat.st_mtime_ns + 2_000_000))
        elif ticks >= 2:
            raise KeyboardInterrupt

    exit_code = mod.watch_and_run(
        command=["python", "-m", "src.main"],
        watch_dirs=[tmp_path],
        poll_interval=0.01,
        popen_fn=fake_popen,
        sleep_fn=fake_sleep,
    )

    assert exit_code == 0
    assert len(spawned) == 2
    assert spawned[0].terminated is True
    assert spawned[1].terminated is True


def test_seed_dev_boundaries_makefile_and_sql_structure():
    assert SEED_DEV_SQL.exists(), "deployments/docker/seed-dev.sql deve existir"
    assert not SEED_CONTENT_SQL.exists(), (
        "seed-content.sql pertence à #59 e não deve ser criado aqui"
    )

    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    phony_match = re.search(r"^\.PHONY:\s*(.+)$", makefile, re.MULTILINE)
    assert phony_match is not None
    assert "seed-dev" in phony_match.group(1).split()

    seed_target = re.search(
        r"^seed-dev:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert seed_target is not None
    recipe = seed_target.group(1)
    assert "deployments/docker/seed-dev.sql" in recipe
    assert "ON_ERROR_STOP=1" in recipe

    sql = _sql_without_comments(SEED_DEV_SQL)
    assert "publicado" in sql
    assert "rascunho" in sql
    assert "latitude" in sql and "longitude" in sql
    assert "quiz_questions" in sql and "quiz_options" in sql
    assert "telemetry_events" in sql
    assert "ON CONFLICT" in sql.upper()


def test_flutter_manifests_entitlements_branding_and_config_boundaries():
    main_manifest = ET.parse(
        CLIENT_DIR / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    ).getroot()
    android_ns = "{http://schemas.android.com/apk/res/android}"
    permissions = [
        elem.attrib.get(f"{android_ns}name")
        for elem in main_manifest.findall("uses-permission")
    ]
    assert "android.permission.INTERNET" in permissions
    main_app = main_manifest.find("application")
    assert main_app is not None
    assert main_app.attrib.get(f"{android_ns}usesCleartextTraffic") != "true"

    debug_manifest = ET.parse(
        CLIENT_DIR / "android" / "app" / "src" / "debug" / "AndroidManifest.xml"
    ).getroot()
    debug_app = debug_manifest.find("application")
    assert debug_app is not None
    assert debug_app.attrib.get(f"{android_ns}usesCleartextTraffic") == "true"

    entitlements = (
        CLIENT_DIR / "macos" / "Runner" / "DebugProfile.entitlements"
    ).read_text(encoding="utf-8")
    assert "com.apple.security.network.client" in entitlements

    index_html = (CLIENT_DIR / "web" / "index.html").read_text(encoding="utf-8")
    assert "<title>DSM Conecta</title>" in index_html
    assert 'content="DSM Conecta"' in index_html
    assert "<title>client</title>" not in index_html

    manifest_json = json.loads(
        (CLIENT_DIR / "web" / "manifest.json").read_text(encoding="utf-8")
    )
    assert manifest_json["name"] == "DSM Conecta"
    assert manifest_json["short_name"] == "DSM Conecta"

    linux_app = (CLIENT_DIR / "linux" / "runner" / "my_application.cc").read_text(
        encoding="utf-8"
    )
    assert 'gtk_header_bar_set_title(header_bar, "DSM Conecta");' in linux_app
    assert 'gtk_window_set_title(window, "DSM Conecta");' in linux_app
    assert '"client"' not in linux_app

    dev_cfg = json.loads((CLIENT_DIR / "config" / "dev.json").read_text(encoding="utf-8"))
    remote_cfg = json.loads(
        (CLIENT_DIR / "config" / "remote.json").read_text(encoding="utf-8")
    )
    assert dev_cfg["API_BASE_URL"] == ""
    assert dev_cfg["WS_BASE_URL"] == ""
    assert remote_cfg["API_BASE_URL"].startswith("https://")
    assert "WS_BASE_URL" in remote_cfg


def test_makefile_defines_deterministic_web_port_target():
    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    phony_match = re.search(r"^\.PHONY:\s*(.+)$", makefile, re.MULTILINE)
    assert phony_match is not None
    assert "run-client-web" in phony_match.group(1).split()

    web_target = re.search(
        r"^run-client-web:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert web_target is not None
    recipe = web_target.group(1)
    assert "--web-port=8080" in recipe
    assert "--dart-define-from-file=config/dev.json" in recipe


@pytest.mark.integration
@requires_db
def test_seed_dev_sql_is_idempotent_on_consecutive_runs():
    tables = (
        "admin_users",
        "course_info",
        "curriculum_subjects",
        "projects",
        "testimonials",
        "events",
        "faqs",
        "quiz_questions",
        "quiz_options",
        "contact_messages",
        "telemetry_events",
    )

    def _snapshot_counts() -> dict[str, int]:
        counts: dict[str, int] = {}
        for table in tables:
            rows = _query(f"SELECT COUNT(*) FROM {table};")
            counts[table] = int(rows[0])
        return counts

    sql_text = SEED_DEV_SQL.read_text(encoding="utf-8")
    seeded_ids = re.findall(
        r"61000000-0000-4000-8000-[0-9a-f]{12}",
        sql_text,
        re.IGNORECASE,
    )
    assert seeded_ids, "seed-dev.sql deve usar UUIDs determinísticos prefixados"
    unique_ids_sql = ", ".join(f"'{uid}'" for uid in sorted(set(seeded_ids)))

    preexisting_ids = set(
        _query(
            f"""
            SELECT id::text FROM admin_users WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM course_info WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM curriculum_subjects WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM projects WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM testimonials WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM events WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM faqs WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM quiz_questions WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM quiz_options WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM contact_messages WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT event_id::text FROM telemetry_events WHERE event_id IN ({unique_ids_sql});
            """
        )
    )

    try:
        first = _psql(sql_text)
        assert first.returncode == 0, first.stderr
        counts_after_first = _snapshot_counts()

        for table in tables:
            assert counts_after_first[table] > 0, (
                f"Tabela {table} deveria conter registros após seed-dev.sql"
            )

        second = _psql(sql_text)
        assert second.returncode == 0, second.stderr
        counts_after_second = _snapshot_counts()

        assert counts_after_second == counts_after_first

        draft_count = int(
            _query(
                "SELECT COUNT(*) FROM projects WHERE status = 'rascunho' "
                f"AND id IN ({unique_ids_sql});"
            )[0]
        )
        assert draft_count >= 1

        geofence_events = int(
            _query(
                "SELECT COUNT(*) FROM events "
                "WHERE status = 'publicado' AND latitude IS NOT NULL "
                "AND longitude IS NOT NULL AND ends_at > now() "
                f"AND id IN ({unique_ids_sql});"
            )[0]
        )
        assert geofence_events >= 1

        recent_telemetry = int(
            _query(
                "SELECT COUNT(*) FROM telemetry_events "
                "WHERE timestamp >= now() - INTERVAL '7 days' "
                f"AND event_id IN ({unique_ids_sql});"
            )[0]
        )
        assert recent_telemetry >= 1
    finally:
        cleanup_ids = [uid for uid in sorted(set(seeded_ids)) if uid not in preexisting_ids]
        if cleanup_ids:
            cleanup_sql_list = ", ".join(f"'{uid}'" for uid in cleanup_ids)
            _psql(
                f"""
                DELETE FROM telemetry_events WHERE event_id IN ({cleanup_sql_list});
                DELETE FROM contact_messages WHERE id IN ({cleanup_sql_list});
                DELETE FROM quiz_options WHERE id IN ({cleanup_sql_list});
                DELETE FROM quiz_questions WHERE id IN ({cleanup_sql_list});
                DELETE FROM faqs WHERE id IN ({cleanup_sql_list});
                DELETE FROM events WHERE id IN ({cleanup_sql_list});
                DELETE FROM testimonials WHERE id IN ({cleanup_sql_list});
                DELETE FROM projects WHERE id IN ({cleanup_sql_list});
                DELETE FROM curriculum_subjects WHERE id IN ({cleanup_sql_list});
                DELETE FROM course_info WHERE id IN ({cleanup_sql_list});
                DELETE FROM admin_users WHERE id IN ({cleanup_sql_list});
                """
            )
