from __future__ import annotations

import csv
import importlib.util
import io
import json
import sys
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
EXPORTER_SCRIPT = REPO_ROOT / "scripts" / "export_open_data.py"
DATASETS_DIR = REPO_ROOT / "docs" / "open-data" / "datasets"
DATA_DICTIONARY_PATH = REPO_ROOT / "docs" / "open-data" / "data-dictionary.md"
SOCIAL_REPORT_PATH = REPO_ROOT / "docs" / "social-action" / "relatorio-devolutiva.md"
CHANGELOG_PATH = REPO_ROOT / "CHANGELOG.md"
WINDOWS_MANIFEST_PATH = (
    REPO_ROOT / "apps" / "client" / "windows" / "runner" / "runner.exe.manifest"
)
DEPLOY_WORKFLOW_PATH = REPO_ROOT / ".github" / "workflows" / "deploy.yml"
MAKEFILE_PATH = REPO_ROOT / "Makefile"

EXPECTED_CSV_HEADERS = [
    "bucket",
    "category",
    "source",
    "screen_name",
    "event_ref_id",
    "quiz_profile",
    "event_count",
    "visitor_count_sum",
    "avg_duration_seconds",
]

FORBIDDEN_PII_FIELDS = {
    "session_id",
    "event_id",
    "ip",
    "ip_address",
    "email",
    "sender_email",
    "sender_name",
    "user_agent",
    "password",
    "password_hash",
    "cpf",
}


def _load_exporter_module():
    assert EXPORTER_SCRIPT.exists(), "scripts/export_open_data.py deve existir"
    spec = importlib.util.spec_from_file_location("export_open_data", EXPORTER_SCRIPT)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules["export_open_data"] = module
    spec.loader.exec_module(module)
    return module


def test_auditor_accepts_compliant_csv_and_json():
    mod = _load_exporter_module()

    valid_csv = (
        "bucket,category,source,screen_name,event_ref_id,quiz_profile,"
        "event_count,visitor_count_sum,avg_duration_seconds\n"
        "2026-12-06T00:00:00+00:00,interacao_tela,app_mobile,/projetos,,,48,0,4.25\n"
        "2026-12-06T00:00:00+00:00,questionario_vocacional,app_web,,,fullstack,12,0,\n"
    )
    csv_summary = mod.audit_csv_dataset(valid_csv)
    assert csv_summary["row_count"] == 2
    assert csv_summary["min_event_count"] == 12
    assert csv_summary["total_events"] == 60

    valid_json = {
        "granularity": "day",
        "from": "2026-11-06T00:00:00Z",
        "to": "2026-12-06T23:59:59Z",
        "public_only": True,
        "privacy_policy": {"min_group_size": 10, "anonymized": True},
        "items": [
            {
                "bucket": "2026-12-06T00:00:00Z",
                "category": "interacao_tela",
                "source": "app_mobile",
                "screen_name": "/projetos",
                "event_ref_id": "",
                "quiz_profile": "",
                "event_count": 48,
                "visitor_count_sum": 0,
                "avg_duration_seconds": 4.25,
            }
        ],
    }
    json_summary = mod.audit_json_dataset(valid_json)
    assert json_summary["row_count"] == 1
    assert json_summary["min_event_count"] == 48


def test_auditor_rejects_rn08_violation_below_ten():
    mod = _load_exporter_module()

    bad_csv = (
        "bucket,category,source,screen_name,event_ref_id,quiz_profile,"
        "event_count,visitor_count_sum,avg_duration_seconds\n"
        "2026-12-06T00:00:00+00:00,interacao_tela,app_mobile,/projetos,,,9,0,4.25\n"
    )
    with pytest.raises(ValueError, match="RN08"):
        mod.audit_csv_dataset(bad_csv)

    bad_json = {
        "granularity": "day",
        "from": "2026-11-06T00:00:00Z",
        "to": "2026-12-06T23:59:59Z",
        "public_only": True,
        "privacy_policy": {"min_group_size": 10, "anonymized": True},
        "items": [
            {
                "bucket": "2026-12-06T00:00:00Z",
                "category": "interacao_tela",
                "source": "app_mobile",
                "screen_name": "/projetos",
                "event_ref_id": "",
                "quiz_profile": "",
                "event_count": 5,
                "visitor_count_sum": 0,
                "avg_duration_seconds": None,
            }
        ],
    }
    with pytest.raises(ValueError, match="RN08"):
        mod.audit_json_dataset(bad_json)


def test_auditor_rejects_rnf16_forbidden_pii_fields():
    mod = _load_exporter_module()

    pii_csv = (
        "bucket,category,source,session_id,event_count\n"
        "2026-12-06T00:00:00+00:00,interacao_tela,app_mobile,550e8400-e29b-41d4-a716-446655440000,15\n"
    )
    with pytest.raises(ValueError, match="RNF16|cabeçalho"):
        mod.audit_csv_dataset(pii_csv)

    pii_json = {
        "granularity": "day",
        "from": "2026-11-06T00:00:00Z",
        "to": "2026-12-06T23:59:59Z",
        "public_only": True,
        "privacy_policy": {"min_group_size": 10, "anonymized": True},
        "items": [
            {
                "bucket": "2026-12-06T00:00:00Z",
                "category": "interacao_tela",
                "source": "app_mobile",
                "screen_name": "/projetos",
                "event_ref_id": "",
                "quiz_profile": "",
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "event_count": 20,
                "visitor_count_sum": 0,
                "avg_duration_seconds": None,
            }
        ],
    }
    with pytest.raises(ValueError, match="RNF16"):
        mod.audit_json_dataset(pii_json)


def test_versioned_open_datasets_comply_with_rnf03_rn08_and_rnf16():
    mod = _load_exporter_module()

    readme = DATASETS_DIR / "README.md"
    manifest_file = DATASETS_DIR / "manifest.json"
    assert readme.is_file(), "docs/open-data/datasets/README.md deve existir"
    assert "data-dictionary.md" in readme.read_text(encoding="utf-8")
    assert manifest_file.is_file(), "docs/open-data/datasets/manifest.json deve existir"

    day_csv = DATASETS_DIR / "dsm-conecta-dados-abertos-day.csv"
    day_json = DATASETS_DIR / "dsm-conecta-dados-abertos-day.json"
    assert day_csv.is_file(), "Dataset CSV diário deve existir"
    assert day_json.is_file(), "Dataset JSON diário deve existir"

    csv_text = day_csv.read_text(encoding="utf-8")
    csv_summary = mod.audit_csv_dataset(csv_text)
    assert csv_summary["row_count"] > 0
    assert csv_summary["min_event_count"] >= 10

    reader = csv.DictReader(io.StringIO(csv_text))
    assert reader.fieldnames == EXPECTED_CSV_HEADERS
    assert not (set(reader.fieldnames or []) & FORBIDDEN_PII_FIELDS)

    json_payload = json.loads(day_json.read_text(encoding="utf-8"))
    json_summary = mod.audit_json_dataset(json_payload)
    assert json_summary["row_count"] == csv_summary["row_count"]
    assert json_summary["total_events"] == csv_summary["total_events"]


def test_social_action_report_and_changelog_exist():
    assert SOCIAL_REPORT_PATH.is_file(), (
        "docs/social-action/relatorio-devolutiva.md deve existir"
    )
    report_text = SOCIAL_REPORT_PATH.read_text(encoding="utf-8")
    for required in ("RN08", "RNF16", "data-dictionary.md", "docs/open-data/datasets"):
        assert required in report_text, f"Trecho '{required}' ausente no relatório de devolutiva"

    assert CHANGELOG_PATH.is_file(), "CHANGELOG.md deve existir"
    changelog = CHANGELOG_PATH.read_text(encoding="utf-8")
    for required in ("v1.0.0", "v0.1.0", "Iteração 0", "Iteração 6"):
        assert required in changelog, f"Trecho '{required}' ausente no CHANGELOG.md"


def test_windows_runner_manifest_and_deploy_smoke_check_configured():
    assert WINDOWS_MANIFEST_PATH.is_file(), (
        "apps/client/windows/runner/runner.exe.manifest deve estar versionado para build Windows"
    )
    manifest_xml = WINDOWS_MANIFEST_PATH.read_text(encoding="utf-8")
    assert "PerMonitorV2" in manifest_xml

    deploy_yml = DEPLOY_WORKFLOW_PATH.read_text(encoding="utf-8")
    assert "/health" in deploy_yml, "deploy.yml deve executar smoke check de /health após subir containers"
    assert "/api/v1/course" in deploy_yml, (
        "deploy.yml deve validar /api/v1/course após o deploy na OCI"
    )
    assert "seed-content.sql" in deploy_yml

    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    assert "export-open-data" in makefile
