import re
import tomllib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PYPROJECT_PATH = REPO_ROOT / "pyproject.toml"
MAKEFILE_PATH = REPO_ROOT / "Makefile"
CI_WORKFLOW_PATH = REPO_ROOT / ".github" / "workflows" / "ci.yml"


def _assert_covers_ingestor_at_least_70(command_block: str) -> None:
    assert re.search(r"--cov=(?:apps/ingestor(?:/src)?|apps)(?:\s|$)", command_block), (
        f"Esperado alvo de cobertura cobrindo apps/ingestor em: {command_block!r}"
    )
    match = re.search(r"--cov-fail-under=(\d+)", command_block)
    assert match is not None, f"--cov-fail-under ausente em: {command_block!r}"
    assert int(match.group(1)) >= 70


def test_pyproject_omits_tests_from_coverage():
    data = tomllib.loads(PYPROJECT_PATH.read_text(encoding="utf-8"))
    omit = data.get("tool", {}).get("coverage", {}).get("run", {}).get("omit", [])
    assert any("tests" in pattern for pattern in omit)


def test_makefile_test_target_enforces_ingestor_and_gateway_coverage():
    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    test_target = re.search(
        r"^test:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert test_target is not None
    recipe = test_target.group(1)
    assert "uv run pytest" in recipe
    assert re.search(r'-m\s+["\']not integration["\']', recipe)
    _assert_covers_ingestor_at_least_70(recipe)
    gateway_match = re.search(
        r"uv run pytest.*-m\s+[\"']not integration[\"'].*--cov=apps/gateway/src.*--cov-fail-under=(\d+)",
        recipe,
    )
    assert gateway_match is not None, (
        f"Esperado gate de cobertura >= 70% para apps/gateway/src em: {recipe!r}"
    )
    assert int(gateway_match.group(1)) >= 70
    assert "$(FLUTTER) test" in recipe


def test_makefile_install_target_runs_fvm_install_matching_fvmrc():
    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    install_target = re.search(
        r"^install:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert install_target is not None
    recipe = install_target.group(1)
    assert "fvm install" in recipe
    fvmrc = (REPO_ROOT / "apps" / "client" / ".fvmrc").read_text(encoding="utf-8")
    assert '"3.47.9"' in fvmrc


def test_ci_workflow_enforces_ingestor_coverage_above_70_percent():
    workflow = CI_WORKFLOW_PATH.read_text(encoding="utf-8")
    python_job = re.search(
        r"^\s{2}test-python:\n(.*?)(?=^\s{2}[a-z0-9_-]+:|\Z)",
        workflow,
        re.MULTILINE | re.DOTALL,
    )
    assert python_job is not None
    body = python_job.group(1)
    assert 'uv run pytest -m "not integration"' in body
    _assert_covers_ingestor_at_least_70(body)


def test_ci_workflow_enforces_gateway_coverage_above_70_percent():
    workflow = CI_WORKFLOW_PATH.read_text(encoding="utf-8")
    python_job = re.search(
        r"^\s{2}test-python:\n(.*?)(?=^\s{2}[a-z0-9_-]+:|\Z)",
        workflow,
        re.MULTILINE | re.DOTALL,
    )
    assert python_job is not None
    body = python_job.group(1)
    match = re.search(
        r"uv run pytest.*--cov=apps/gateway/src.*--cov-fail-under=(\d+)",
        body,
    )
    assert match is not None, (
        f"Esperado gate de cobertura >= 70% para apps/gateway/src em: {body!r}"
    )
    assert int(match.group(1)) >= 70
