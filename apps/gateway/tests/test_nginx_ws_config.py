from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
NGINX_CONF_PATH = REPO_ROOT / "deployments" / "docker" / "nginx.conf"


def test_nginx_conf_proxies_ws_before_root_location():
    content = NGINX_CONF_PATH.read_text(encoding="utf-8")

    ws_match = re.search(
        r"location\s+/api/v1/ws/\s*\{(.*?)\}",
        content,
        re.DOTALL,
    )
    assert ws_match is not None, "Bloco 'location /api/v1/ws/' ausente no nginx.conf"

    root_match = re.search(r"location\s+/\s*\{", content)
    assert root_match is not None, "Bloco 'location /' ausente no nginx.conf"
    assert ws_match.start() < root_match.start(), (
        "'location /api/v1/ws/' deve aparecer antes de 'location /'"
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
        "proxy_set_header X-Forwarded-Proto $scheme;",
        "proxy_read_timeout 3600s;",
        "proxy_send_timeout 3600s;",
    ):
        assert expected in ws_block, f"Diretiva ausente em /api/v1/ws/: {expected}"
