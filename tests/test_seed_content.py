import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
DOCKER_DIR = REPO_ROOT / "deployments" / "docker"
SEED_CONTENT_SQL = DOCKER_DIR / "seed-content.sql"
MAKEFILE_PATH = REPO_ROOT / "Makefile"
README_PATH = REPO_ROOT / "README.md"
CONSENT_DOC_PATH = REPO_ROOT / "docs" / "privacy" / "termo-de-consentimento.md"
DEMO_SCRIPT_PATH = REPO_ROOT / "docs" / "presentation" / "roteiro-demonstracao.md"
PRESENTATION_PATH = REPO_ROOT / "docs" / "presentation" / "apresentacao-final.md"

DB_CONTAINER = os.getenv("DB_CONTAINER", "dsm_db")
PSQL = 'psql -X -q -t -A -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
SEED_UUID_PATTERN = r"59000000-0000-4000-8000-[0-9a-f]{12}"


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


def test_seed_content_makefile_and_sql_contract():
    assert SEED_CONTENT_SQL.exists(), "deployments/docker/seed-content.sql deve existir"

    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    phony_match = re.search(r"^\.PHONY:\s*(.+)$", makefile, re.MULTILINE)
    assert phony_match is not None
    assert "seed-content" in phony_match.group(1).split()

    seed_target = re.search(
        r"^seed-content:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert seed_target is not None
    recipe = seed_target.group(1)
    assert "deployments/docker/seed-content.sql" in recipe
    assert "ON_ERROR_STOP=1" in recipe

    sql = _sql_without_comments(SEED_CONTENT_SQL)
    for table in (
        "course_info",
        "curriculum_subjects",
        "projects",
        "testimonials",
        "events",
        "faqs",
        "quiz_questions",
        "quiz_options",
    ):
        assert f"INSERT INTO {table}" in sql, f"Tabela {table} ausente em seed-content.sql"

    assert "ON CONFLICT" in sql.upper()
    assert "'publicado'" in sql
    assert "'rascunho'" not in sql
    assert "'pendente_aprovacao'" not in sql

    seeded_ids = re.findall(SEED_UUID_PATTERN, sql, re.IGNORECASE)
    assert len(set(seeded_ids)) >= 50, (
        "seed-content.sql deve conter catálogo institucional completo com UUIDs determinísticos"
    )

    deploy_workflow = (REPO_ROOT / ".github" / "workflows" / "deploy.yml").read_text(
        encoding="utf-8"
    )
    assert "deployments/docker/seed-content.sql" in deploy_workflow, (
        "deploy.yml deve copiar deployments/docker/seed-content.sql para a VM OCI"
    )


def test_seed_content_quiz_weights_are_balanced():
    sql = _sql_without_comments(SEED_CONTENT_SQL)
    options_section_match = re.search(
        r"INSERT INTO quiz_options\b(.*?)ON CONFLICT",
        sql,
        re.IGNORECASE | re.DOTALL,
    )
    assert options_section_match is not None, "Bloco INSERT INTO quiz_options não encontrado"

    weight_tuples = re.findall(
        r",\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)",
        options_section_match.group(1),
    )
    assert len(weight_tuples) >= 24, (
        "Questionário institucional deve conter ao menos 6 questões com 4 alternativas cada"
    )
    assert len(weight_tuples) % 4 == 0

    totals = [0, 0, 0, 0]
    for _display_order, w_front, w_back, w_infra, w_full in weight_tuples:
        totals[0] += int(w_front)
        totals[1] += int(w_back)
        totals[2] += int(w_infra)
        totals[3] += int(w_full)

    assert totals[0] > 0
    assert len(set(totals)) == 1, (
        f"Pesos do questionário vocacional devem ser balanceados entre os 4 perfis: {totals}"
    )


def test_lgpd_consent_term_exists_and_aligns_with_requirements():
    assert CONSENT_DOC_PATH.exists(), "docs/privacy/termo-de-consentimento.md deve existir"
    content = CONSENT_DOC_PATH.read_text(encoding="utf-8")

    expected_fragments = (
        "13.709/2018",
        "session_id",
        "UUID v4",
        "Telemetria de Navegação",
        "Sensores do Dispositivo",
        "RN01",
        "RF12",
        "90 dias",
        "5 anos",
        "RN08",
        "10",
        "data-dictionary.md",
    )
    for fragment in expected_fragments:
        assert fragment in content, f"Trecho obrigatório ausente no termo LGPD: {fragment}"


def test_final_documentation_and_presentation_artifacts_exist():
    assert DEMO_SCRIPT_PATH.exists(), "docs/presentation/roteiro-demonstracao.md deve existir"
    assert PRESENTATION_PATH.exists(), "docs/presentation/apresentacao-final.md deve existir"

    demo = DEMO_SCRIPT_PATH.read_text(encoding="utf-8")
    for fragment in ("Android", "Web", "Desktop", "RF08", "RF09", "RF12", "RN07", "RN08"):
        assert fragment in demo, f"Elemento obrigatório ausente no roteiro de demonstração: {fragment}"

    readme = README_PATH.read_text(encoding="utf-8")
    for fragment in (
        "make seed-content",
        "make run-simulator",
        "docs/open-data/data-dictionary.md",
        "docs/privacy/termo-de-consentimento.md",
        "docs/reports/load_test_report.md",
        "docs/presentation/roteiro-demonstracao.md",
        "/docs",
        "build-client-apk",
        "build-client-web",
        "build-client-linux",
    ):
        assert fragment in readme, f"Referência obrigatória ausente no README.md: {fragment}"


@pytest.mark.integration
@requires_db
def test_seed_content_sql_is_idempotent_on_consecutive_runs():
    tables = (
        "course_info",
        "curriculum_subjects",
        "projects",
        "testimonials",
        "events",
        "faqs",
        "quiz_questions",
        "quiz_options",
    )

    def _snapshot_counts() -> dict[str, int]:
        return {
            table: int(_query(f"SELECT COUNT(*) FROM {table};")[0])
            for table in tables
        }

    sql_text = SEED_CONTENT_SQL.read_text(encoding="utf-8")
    seeded_ids = sorted(set(re.findall(SEED_UUID_PATTERN, sql_text, re.IGNORECASE)))
    assert seeded_ids, "seed-content.sql deve usar UUIDs determinísticos prefixados"
    unique_ids_sql = ", ".join(f"'{uid}'" for uid in seeded_ids)

    preexisting_ids = set(
        _query(
            f"""
            SELECT id::text FROM course_info WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM curriculum_subjects WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM projects WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM testimonials WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM events WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM faqs WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM quiz_questions WHERE id IN ({unique_ids_sql})
            UNION ALL SELECT id::text FROM quiz_options WHERE id IN ({unique_ids_sql});
            """
        )
    )

    try:
        first = _psql(sql_text)
        assert first.returncode == 0, first.stderr
        counts_after_first = _snapshot_counts()

        for table in tables:
            assert counts_after_first[table] > 0, (
                f"Tabela {table} deveria conter registros após seed-content.sql"
            )

        second = _psql(sql_text)
        assert second.returncode == 0, second.stderr
        counts_after_second = _snapshot_counts()

        assert counts_after_second == counts_after_first, (
            "Segunda execução de seed-content.sql não deve duplicar registros"
        )

        semesters = sorted(
            int(s)
            for s in _query(
                "SELECT DISTINCT semester FROM curriculum_subjects "
                f"WHERE status = 'publicado' AND id IN ({unique_ids_sql});"
            )
        )
        assert semesters == [1, 2, 3, 4, 5, 6]

        roles = set(
            _query(
                "SELECT DISTINCT author_role FROM testimonials "
                f"WHERE status = 'publicado' AND id IN ({unique_ids_sql});"
            )
        )
        assert roles == {"estudante", "egresso"}

        weight_sums_row = _query(
            "SELECT "
            "SUM(weight_frontend_mobile), "
            "SUM(weight_backend_dados), "
            "SUM(weight_infra_iot), "
            "SUM(weight_fullstack) "
            f"FROM quiz_options WHERE id IN ({unique_ids_sql});"
        )[0]
        weight_sums = [int(v) for v in weight_sums_row.split("|")]
        assert weight_sums[0] > 0 and len(set(weight_sums)) == 1, (
            f"Pesos persistidos no banco devem ser balanceados: {weight_sums}"
        )

        non_published = int(
            _query(
                f"""
                SELECT COUNT(*) FROM (
                    SELECT status FROM course_info WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM curriculum_subjects WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM projects WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM testimonials WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM events WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM faqs WHERE id IN ({unique_ids_sql})
                    UNION ALL SELECT status FROM quiz_questions WHERE id IN ({unique_ids_sql})
                ) s WHERE status <> 'publicado';
                """
            )[0]
        )
        assert non_published == 0
    finally:
        cleanup_ids = [uid for uid in seeded_ids if uid not in preexisting_ids]
        if cleanup_ids:
            cleanup_sql_list = ", ".join(f"'{uid}'" for uid in cleanup_ids)
            _psql(
                f"""
                DELETE FROM quiz_options WHERE id IN ({cleanup_sql_list});
                DELETE FROM quiz_questions WHERE id IN ({cleanup_sql_list});
                DELETE FROM faqs WHERE id IN ({cleanup_sql_list});
                DELETE FROM events WHERE id IN ({cleanup_sql_list});
                DELETE FROM testimonials WHERE id IN ({cleanup_sql_list});
                DELETE FROM projects WHERE id IN ({cleanup_sql_list});
                DELETE FROM curriculum_subjects WHERE id IN ({cleanup_sql_list});
                DELETE FROM course_info WHERE id IN ({cleanup_sql_list});
                """
            )
