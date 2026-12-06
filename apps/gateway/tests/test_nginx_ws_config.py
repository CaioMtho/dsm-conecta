from __future__ import annotations

import re
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[3]
NGINX_TEMPLATES_DIR = REPO_ROOT / "deployments" / "docker" / "nginx"


@pytest.mark.parametrize(
    ("template_name", "expected_proto"),
    [
        ("http.conf.template", "$scheme"),
        ("https.conf.template", "https"),
    ],
)
def test_nginx_conf_proxies_ws_and_api_before_spa_root(
    template_name: str, expected_proto: str
):
    template_path = NGINX_TEMPLATES_DIR / template_name
    content = template_path.read_text(encoding="utf-8")

    assert "include /etc/nginx/mime.types;" in content
    assert "default_type application/octet-stream;" in content

    ws_match = re.search(
        r"location\s+/api/v1/ws/\s*\{(.*?)\}",
        content,
        re.DOTALL,
    )
    assert ws_match is not None, (
        f"Bloco 'location /api/v1/ws/' ausente no {template_name}"
    )

    api_match = re.search(
        r"location\s+/api/\s*\{(.*?)\}",
        content,
        re.DOTALL,
    )
    assert api_match is not None, (
        f"Bloco 'location /api/' ausente no {template_name}"
    )
    assert "proxy_pass http://gateway:8000;" in api_match.group(1)

    for exact_route in ("/health", "/docs", "/redoc", "/openapi.json"):
        exact_match = re.search(
            rf"location\s+=\s+{re.escape(exact_route)}\s*\{{(.*?)\}}",
            content,
            re.DOTALL,
        )
        assert exact_match is not None, (
            f"Bloco 'location = {exact_route}' ausente no {template_name}"
        )
        assert "proxy_pass http://gateway:8000;" in exact_match.group(1)

    mqtt_match = re.search(
        r"location\s+/mqtt\s*\{(.*?)\}",
        content,
        re.DOTALL,
    )
    assert mqtt_match is not None, (
        f"Bloco 'location /mqtt' ausente no {template_name}"
    )
    assert "proxy_pass http://broker:9001;" in mqtt_match.group(1)

    spa_root_match = re.search(
        r"location\s+/\s*\{[^}]*root\s+/usr/share/nginx/html;[^}]*try_files\s+\$uri\s+\$uri/\s+/index\.html\s+@web_placeholder;[^}]*\}",
        content,
        re.DOTALL,
    )
    assert spa_root_match is not None, (
        f"Bloco SPA Flutter Web 'location /' ausente no {template_name}"
    )
    assert ws_match.start() < spa_root_match.start(), (
        f"'location /api/v1/ws/' deve aparecer antes do SPA 'location /' em {template_name}"
    )
    assert api_match.start() < spa_root_match.start(), (
        f"'location /api/' deve aparecer antes do SPA 'location /' em {template_name}"
    )

    ws_block = ws_match.group(1)
    for expected in (
        "proxy_pass http://gateway:8000;",
        "proxy_http_version 1.1;",
        "proxy_set_header Upgrade $http_upgrade;",
        'proxy_set_header Connection "Upgrade";',
        "proxy_set_header Host $host;",
        "proxy_set_header X-Real-IP $remote_addr;",
        "proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;",
        f"proxy_set_header X-Forwarded-Proto {expected_proto};",
        "proxy_read_timeout 3600s;",
        "proxy_send_timeout 3600s;",
    ):
        assert expected in ws_block, (
            f"Diretiva ausente em /api/v1/ws/ ({template_name}): {expected}"
        )
