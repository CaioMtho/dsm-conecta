from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
DOCKER_DIR = REPO_ROOT / "deployments" / "docker"
NGINX_TEMPLATES_DIR = DOCKER_DIR / "nginx"
HTTP_TEMPLATE = NGINX_TEMPLATES_DIR / "http.conf.template"
HTTPS_TEMPLATE = NGINX_TEMPLATES_DIR / "https.conf.template"
ENTRYPOINT_NGINX = DOCKER_DIR / "entrypoint-nginx.sh"
SETUP_TLS_SCRIPT = DOCKER_DIR / "setup-tls-duckdns.sh"
FALLBACK_INDEX_HTML = NGINX_TEMPLATES_DIR / "fallback-index.html"
WEB_GITKEEP = DOCKER_DIR / "web" / ".gitkeep"
COMPOSE_FILE = REPO_ROOT / "deployments" / "docker-compose.yml"


def _require_docker_and_openssl() -> None:
    if shutil.which("docker") is None:
        pytest.skip("docker não disponível no ambiente")
    if shutil.which("openssl") is None:
        pytest.skip("openssl não disponível no ambiente")


def _render_template(template_path: Path, domain: str) -> str:
    env = os.environ.copy()
    env["DUCKDNS_DOMAIN"] = domain
    result = subprocess.run(
        ["envsubst", "${DUCKDNS_DOMAIN}"],
        input=template_path.read_text(encoding="utf-8"),
        text=True,
        capture_output=True,
        env=env,
        check=True,
    )
    return result.stdout


def _run_nginx_t(rendered_conf: str, tmp_path: Path, certs_dir: Path | None = None) -> subprocess.CompletedProcess[str]:
    conf_file = tmp_path / "nginx.conf"
    conf_file.write_text(rendered_conf, encoding="utf-8")

    cmd = [
        "docker",
        "run",
        "--rm",
        "--add-host",
        "gateway:127.0.0.1",
        "--add-host",
        "broker:127.0.0.1",
        "-v",
        f"{conf_file}:/etc/nginx/nginx.conf:ro",
    ]
    if certs_dir is not None:
        cmd.extend(["-v", f"{certs_dir}:/etc/letsencrypt:ro"])
    cmd.extend(["nginx:latest", "nginx", "-t"])

    return subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)


def test_nginx_templates_and_scripts_exist_and_are_executable():
    assert HTTP_TEMPLATE.is_file()
    assert HTTPS_TEMPLATE.is_file()
    assert ENTRYPOINT_NGINX.is_file()
    assert SETUP_TLS_SCRIPT.is_file()
    assert FALLBACK_INDEX_HTML.is_file(), "deployments/docker/nginx/fallback-index.html deve existir"
    assert WEB_GITKEEP.is_file(), "deployments/docker/web/.gitkeep deve existir"
    assert os.access(ENTRYPOINT_NGINX, os.X_OK), "entrypoint-nginx.sh deve ser executável"
    assert os.access(SETUP_TLS_SCRIPT, os.X_OK), "setup-tls-duckdns.sh deve ser executável"

    compose_content = COMPOSE_FILE.read_text(encoding="utf-8")
    assert "./docker/web:/usr/share/nginx/html:ro" in compose_content
    assert "http://127.0.0.1:80/health" in compose_content


def test_templates_preserve_nginx_spa_and_proxy_variables_after_envsubst():
    for template_path, domain in (
        (HTTP_TEMPLATE, "localhost"),
        (HTTPS_TEMPLATE, "test-dsm.duckdns.org"),
    ):
        rendered = _render_template(template_path, domain)
        assert "${DUCKDNS_DOMAIN}" not in rendered
        assert "try_files $uri $uri/ /index.html @web_placeholder;" in rendered
        assert "root /usr/share/nginx/html;" in rendered
        assert "include /etc/nginx/mime.types;" in rendered
        assert 'Cache-Control "no-cache, no-store, must-revalidate"' in rendered

    https_rendered = _render_template(HTTPS_TEMPLATE, "test-dsm.duckdns.org")
    assert https_rendered.count("location = /health") == 2, (
        "https.conf.template deve expor /health na porta 80 (healthcheck Docker) e na porta 443"
    )


def test_http_template_passes_nginx_t(tmp_path: Path):
    _require_docker_and_openssl()
    rendered = _render_template(HTTP_TEMPLATE, "localhost")
    assert "$host" in rendered
    assert "$scheme" in rendered

    result = _run_nginx_t(rendered, tmp_path)
    assert result.returncode == 0, f"nginx -t falhou para HTTP:\n{result.stderr}\n{result.stdout}"


def test_https_template_passes_nginx_t_with_self_signed_cert(tmp_path: Path):
    _require_docker_and_openssl()
    domain = "test-dsm.duckdns.org"
    rendered = _render_template(HTTPS_TEMPLATE, domain)
    assert domain in rendered
    assert "${DUCKDNS_DOMAIN}" not in rendered
    assert "$host" in rendered
    assert "$request_uri" in rendered
    assert "Strict-Transport-Security" in rendered
    assert "TLSv1.2 TLSv1.3" in rendered
    assert "http2 on;" in rendered

    certs_dir = tmp_path / "letsencrypt"
    live_dir = certs_dir / "live" / domain
    live_dir.mkdir(parents=True)

    subprocess.run(
        [
            "openssl",
            "req",
            "-x509",
            "-nodes",
            "-newkey",
            "rsa:2048",
            "-keyout",
            str(live_dir / "privkey.pem"),
            "-out",
            str(live_dir / "fullchain.pem"),
            "-days",
            "1",
            "-subj",
            f"/CN={domain}",
        ],
        check=True,
        capture_output=True,
        text=True,
    )

    result = _run_nginx_t(rendered, tmp_path, certs_dir=certs_dir)
    assert result.returncode == 0, f"nginx -t falhou para HTTPS:\n{result.stderr}\n{result.stdout}"


def test_setup_tls_duckdns_script_valid_bash_syntax():
    result = subprocess.run(
        ["bash", "-n", str(SETUP_TLS_SCRIPT)],
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
