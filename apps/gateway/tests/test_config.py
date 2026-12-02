from pathlib import Path

import pytest
from gateway.config import GatewaySettings
from pydantic import ValidationError

REPO_ROOT = Path(__file__).resolve().parents[3]


def test_default_dev_settings_match_spec(monkeypatch: pytest.MonkeyPatch):
    for var in (
        "DATABASE_URL",
        "JWT_SECRET",
        "JWT_ALGORITHM",
        "JWT_ACCESS_TOKEN_EXPIRE_MINUTES",
        "ADMIN_INITIAL_EMAIL",
        "ADMIN_INITIAL_PASSWORD",
        "ADMIN_INITIAL_NAME",
        "CORS_ALLOWED_ORIGINS",
        "REQUIRE_HTTPS_ADMIN",
    ):
        monkeypatch.delenv(var, raising=False)

    settings = GatewaySettings()

    assert (
        settings.database_url.get_secret_value()
        == "postgresql://dsm_user:dsm_password@db:5432/dsm_conecta"
    )
    assert (
        settings.jwt_secret.get_secret_value()
        == "dev-insecure-change-me-min-32-bytes"
    )
    assert settings.jwt_algorithm == "HS256"
    assert settings.jwt_access_token_expire_minutes == 60
    assert settings.admin_initial_email == "coordenacao@fatec.sp.gov.br"
    assert settings.admin_initial_password.get_secret_value() == "Admin@DSM2026"
    assert settings.admin_initial_name == "Coordenação DSM"
    assert settings.cors_origins == [
        "http://localhost:8080",
        "http://localhost:3000",
        "http://localhost",
    ]
    assert settings.require_https_admin is False


def test_settings_load_from_environment(monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:secretpass@pg:5432/prod")
    monkeypatch.setenv("JWT_SECRET", "a" * 40)
    monkeypatch.setenv("JWT_ACCESS_TOKEN_EXPIRE_MINUTES", "120")
    monkeypatch.setenv("ADMIN_INITIAL_EMAIL", "admin@dsm.edu.br")
    monkeypatch.setenv("ADMIN_INITIAL_PASSWORD", "SuperSecret!123")
    monkeypatch.setenv("ADMIN_INITIAL_NAME", "Admin Prod")
    monkeypatch.setenv(
        "CORS_ALLOWED_ORIGINS", "https://dsm.duckdns.org, https://app.dsm.edu.br"
    )
    monkeypatch.setenv("REQUIRE_HTTPS_ADMIN", "true")

    settings = GatewaySettings()

    assert settings.database_url.get_secret_value() == "postgresql://u:secretpass@pg:5432/prod"
    assert settings.jwt_secret.get_secret_value() == "a" * 40
    assert settings.jwt_access_token_expire_minutes == 120
    assert settings.admin_initial_email == "admin@dsm.edu.br"
    assert settings.admin_initial_password.get_secret_value() == "SuperSecret!123"
    assert settings.admin_initial_name == "Admin Prod"
    assert settings.cors_origins == [
        "https://dsm.duckdns.org",
        "https://app.dsm.edu.br",
    ]
    assert settings.require_https_admin is True


def test_secrets_never_appear_in_repr_or_str():
    settings = GatewaySettings(
        database_url="postgresql://user:super_db_secret@db:5432/dsm",
        jwt_secret="super-secret-jwt-key-minimum-32-bytes-long",
        admin_initial_password="UltraSecretAdminPassword!99",
    )

    rendered = f"{settings!r}\n{settings!s}"
    assert "super_db_secret" not in rendered
    assert "super-secret-jwt-key-minimum-32-bytes-long" not in rendered
    assert "UltraSecretAdminPassword!99" not in rendered


def test_settings_reject_short_jwt_secret():
    with pytest.raises(ValidationError):
        GatewaySettings(jwt_secret="short-secret")


def test_settings_reject_non_hs256_algorithm():
    with pytest.raises(ValidationError):
        GatewaySettings(jwt_algorithm="RS256")  # type: ignore[arg-type]


def test_settings_reject_non_positive_expiration():
    with pytest.raises(ValidationError):
        GatewaySettings(jwt_access_token_expire_minutes=0)


def test_settings_reject_short_admin_password():
    with pytest.raises(ValidationError):
        GatewaySettings(admin_initial_password="1234567")


def test_settings_reject_invalid_database_url():
    with pytest.raises(ValidationError):
        GatewaySettings(database_url="mysql://user:pass@db:3306/dsm")


def test_settings_reject_whitespace_secrets_name_and_cors_wildcard():
    with pytest.raises(ValidationError):
        GatewaySettings(jwt_secret=" " * 40)

    with pytest.raises(ValidationError):
        GatewaySettings(admin_initial_password=" " * 12)

    with pytest.raises(ValidationError):
        GatewaySettings(admin_initial_name="   ")

    with pytest.raises(ValidationError):
        GatewaySettings(cors_allowed_origins="*")


def test_settings_reject_dev_default_secrets_in_production_or_https_mode():
    with pytest.raises(ValidationError):
        GatewaySettings(require_https_admin=True)

    with pytest.raises(ValidationError):
        GatewaySettings(
            require_https_admin=True,
            jwt_secret="production-secret-key-minimum-32-characters",
        )

    with pytest.raises(ValidationError):
        GatewaySettings(
            environment="production",
            admin_initial_password="ProdStrongPassword@2026",
        )

    hardened = GatewaySettings(
        environment="production",
        require_https_admin=True,
        jwt_secret="production-secret-key-minimum-32-characters",
        admin_initial_password="ProdStrongPassword@2026",
    )
    assert hardened.require_https_admin is True


def test_deployment_files_include_gateway_env_and_proxy_headers():
    dockerfile = (
        REPO_ROOT / "deployments" / "docker" / "Dockerfile.gateway"
    ).read_text(encoding="utf-8")
    assert "--proxy-headers" in dockerfile
    assert "--forwarded-allow-ips=*" in dockerfile

    nginx_conf = (REPO_ROOT / "deployments" / "docker" / "nginx.conf").read_text(
        encoding="utf-8"
    )
    assert "proxy_set_header X-Forwarded-Proto $scheme;" in nginx_conf

    dev_compose = (REPO_ROOT / "deployments" / "docker-compose.dev.yml").read_text(
        encoding="utf-8"
    )
    assert "--proxy-headers" in dev_compose
    assert "--forwarded-allow-ips=*" in dev_compose

    compose = (REPO_ROOT / "deployments" / "docker-compose.yml").read_text(
        encoding="utf-8"
    )
    for var in (
        "DATABASE_URL",
        "JWT_SECRET",
        "JWT_ALGORITHM",
        "JWT_ACCESS_TOKEN_EXPIRE_MINUTES",
        "ADMIN_INITIAL_EMAIL",
        "ADMIN_INITIAL_PASSWORD",
        "ADMIN_INITIAL_NAME",
        "CORS_ALLOWED_ORIGINS",
        "REQUIRE_HTTPS_ADMIN",
    ):
        assert var in compose

    for env_path in (
        REPO_ROOT / ".env.example",
        REPO_ROOT / "deployments" / ".env.example",
    ):
        content = env_path.read_text(encoding="utf-8")
        for var in (
            "DATABASE_URL",
            "JWT_SECRET",
            "JWT_ALGORITHM",
            "JWT_ACCESS_TOKEN_EXPIRE_MINUTES",
            "ADMIN_INITIAL_EMAIL",
            "ADMIN_INITIAL_PASSWORD",
            "ADMIN_INITIAL_NAME",
            "CORS_ALLOWED_ORIGINS",
            "REQUIRE_HTTPS_ADMIN",
        ):
            assert var in content
