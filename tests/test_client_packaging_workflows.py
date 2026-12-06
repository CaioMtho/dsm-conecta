from __future__ import annotations

import re
from pathlib import Path

import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent
BUILD_CLIENT_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "build-client.yml"
DEPLOY_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "deploy.yml"
CI_WORKFLOW = REPO_ROOT / ".github" / "workflows" / "ci.yml"
MAKEFILE_PATH = REPO_ROOT / "Makefile"


def test_build_client_workflow_covers_android_web_linux_and_windows():
    assert BUILD_CLIENT_WORKFLOW.is_file(), "Workflow build-client.yml deve existir"
    content = BUILD_CLIENT_WORKFLOW.read_text(encoding="utf-8")
    parsed = yaml.safe_load(content)
    assert isinstance(parsed, dict)
    assert set(parsed["jobs"].keys()) >= {
        "build-android",
        "build-web",
        "build-linux",
        "build-windows",
    }
    assert parsed["jobs"]["build-windows"]["runs-on"] == "windows-latest"
    assert parsed["jobs"]["build-linux"]["runs-on"] == "ubuntu-latest"

    for required in (
        "apps/client/.fvmrc",
        "flutter build apk --release",
        "dsm-conecta-android-apk",
        "flutter build web --release",
        "dsm-conecta-web",
        "flutter build linux --release",
        "dsm-conecta-linux",
        "flutter build windows --release",
        "dsm-conecta-windows",
        "DUCKDNS_DOMAIN",
        "MQTT_WS_SCHEME=wss",
    ):
        assert required in content, f"Esperado '{required}' em build-client.yml"


def test_deploy_workflow_builds_and_uploads_flutter_web_bundle():
    content = DEPLOY_WORKFLOW.read_text(encoding="utf-8")
    parsed = yaml.safe_load(content)
    assert isinstance(parsed, dict)
    assert "build-and-deploy" in parsed["jobs"]

    for required in (
        "subosito/flutter-action@v2",
        "apps/client/.fvmrc",
        "flutter build web --release",
        "deployments/docker/web",
        "MQTT_WS_SCHEME=wss",
    ):
        assert required in content, f"Esperado '{required}' em deploy.yml"


def test_ci_workflow_runs_flutter_test_with_coverage():
    content = CI_WORKFLOW.read_text(encoding="utf-8")
    parsed = yaml.safe_load(content)
    assert isinstance(parsed, dict)
    flutter_steps = parsed["jobs"]["test-flutter"]["steps"]
    commands = "\n".join(step.get("run", "") for step in flutter_steps)
    assert "flutter analyze" in commands
    assert "flutter test --coverage" in commands


def test_makefile_exposes_multiplatform_client_build_targets():
    content = MAKEFILE_PATH.read_text(encoding="utf-8")

    for target, cmd_fragment in (
        ("build-client-apk", "build apk --release"),
        ("build-client-web", "build web --release"),
        ("build-client-linux", "build linux --release"),
    ):
        match = re.search(
            rf"^{re.escape(target)}:\n(.*?)(?=^\S|\Z)",
            content,
            re.MULTILINE | re.DOTALL,
        )
        assert match is not None, f"Alvo '{target}' ausente no Makefile"
        assert cmd_fragment in match.group(1)
