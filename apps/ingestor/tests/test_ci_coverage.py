import re
import tomllib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
PYPROJECT_PATH = REPO_ROOT / "pyproject.toml"
MAKEFILE_PATH = REPO_ROOT / "Makefile"
CI_WORKFLOW_PATH = REPO_ROOT / ".github" / "workflows" / "ci.yml"


def test_pyproject_omits_tests_from_coverage():
    data = tomllib.loads(PYPROJECT_PATH.read_text(encoding="utf-8"))
    omit = data.get("tool", {}).get("coverage", {}).get("run", {}).get("omit", [])
    assert any("tests" in pattern for pattern in omit)


def test_makefile_test_target_enforces_ingestor_coverage():
    makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
    test_target = re.search(
        r"^test:\n(.*?)(?=^\S|\Z)",
        makefile,
        re.MULTILINE | re.DOTALL,
    )
    assert test_target is not None
    recipe = test_target.group(1)
    assert "uv run pytest" in recipe
    assert "--cov=apps/ingestor" in recipe
    assert "--cov-fail-under=70" in recipe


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
    assert "--cov=apps/ingestor" in body
    assert "--cov-fail-under=70" in body
