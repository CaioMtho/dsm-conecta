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
def test_nginx_conf_proxies_ws_before_root_location(
    template_name: str, expected_proto: str
):
    template_path = NGINX_TEMPLATES_DIR / template_name
    content = template_path.read_text(encoding="utf-8")

    ws_match = re.search(
        r"location\s+/api/v1/ws/\s*\{(.*?)\}",
        content,
        re.DOTALL,
    )
    assert ws_match is not None, (
        f"Bloco 'location /api/v1/ws/' ausente no {template_name}"
    )

    root_match = re.search(
        r"location\s+/\s*\{\s*proxy_pass\s+http://gateway:8000;", content
    )
    assert root_match is not None, (
        f"Bloco 'location /' com proxy_pass ausente no {template_name}"
    )
    assert ws_match.start() < root_match.start(), (
        f"'location /api/v1/ws/' deve aparecer antes de 'location /' em {template_name}"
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
