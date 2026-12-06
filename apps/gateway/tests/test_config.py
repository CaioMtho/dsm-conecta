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


def test_cors_origin_regex_enabled_only_in_unhardened_development():
    dev_settings = GatewaySettings(environment="development", require_https_admin=False)
    assert dev_settings.cors_origin_regex is not None

    prod_settings = GatewaySettings(
        environment="production",
        require_https_admin=True,
        jwt_secret="production-secret-key-minimum-32-characters",
        admin_initial_password="ProdStrongPassword@2026",
    )
    assert prod_settings.cors_origin_regex is None

    test_env_settings = GatewaySettings(environment="test", require_https_admin=False)
    assert test_env_settings.cors_origin_regex is None

    https_dev_settings = GatewaySettings(
        environment="development",
        require_https_admin=True,
        jwt_secret="production-secret-key-minimum-32-characters",
        admin_initial_password="ProdStrongPassword@2026",
    )
    assert https_dev_settings.cors_origin_regex is None


def test_deployment_files_include_gateway_env_and_proxy_headers():
    dockerfile = (
        REPO_ROOT / "deployments" / "docker" / "Dockerfile.gateway"
    ).read_text(encoding="utf-8")
    assert "--proxy-headers" in dockerfile
    assert "--forwarded-allow-ips=*" in dockerfile

    http_conf = (
        REPO_ROOT / "deployments" / "docker" / "nginx" / "http.conf.template"
    ).read_text(encoding="utf-8")
    assert "proxy_set_header X-Forwarded-Proto $scheme;" in http_conf

    https_conf = (
        REPO_ROOT / "deployments" / "docker" / "nginx" / "https.conf.template"
    ).read_text(encoding="utf-8")
    assert "proxy_set_header X-Forwarded-Proto https;" in https_conf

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


def test_mqtt_and_anomaly_settings_defaults_env_and_validation(
    monkeypatch: pytest.MonkeyPatch,
):
    for var in (
        "MQTT_ENABLED",
        "MQTT_BROKER_HOST",
        "MQTT_BROKER_PORT",
        "MQTT_BROKER_USER",
        "MQTT_BROKER_PASSWORD",
        "ANOMALY_WINDOW",
        "ANOMALY_BUCKET_SECONDS",
        "ANOMALY_MIN_BUCKETS",
        "ANOMALY_ZSCORE_THRESHOLD",
        "ANOMALY_ZERO_BASELINE_MIN_COUNT",
        "ANOMALY_FLAT_MULTIPLIER",
    ):
        monkeypatch.delenv(var, raising=False)

    defaults = GatewaySettings()
    assert defaults.mqtt_enabled is False
    assert defaults.mqtt_broker_host == "broker"
    assert defaults.mqtt_broker_port == 1883
    assert defaults.mqtt_broker_user == "gateway_user"
    assert defaults.mqtt_broker_password.get_secret_value() == "gateway_pass_dev"
    assert defaults.anomaly_window == "5m"
    assert defaults.anomaly_bucket_seconds == 10
    assert defaults.anomaly_min_buckets == 6
    assert defaults.anomaly_zscore_threshold == 2.0
    assert defaults.anomaly_zero_baseline_min_count == 10
    assert defaults.anomaly_flat_multiplier == 2.0

    monkeypatch.setenv("MQTT_ENABLED", "true")
    monkeypatch.setenv("MQTT_BROKER_HOST", "mqtt.internal")
    monkeypatch.setenv("MQTT_BROKER_PORT", "1884")
    monkeypatch.setenv("MQTT_BROKER_USER", "gw_prod")
    monkeypatch.setenv("MQTT_BROKER_PASSWORD", "UltraSecretMqttPass!42")
    monkeypatch.setenv("ANOMALY_WINDOW", "15m")
    monkeypatch.setenv("ANOMALY_BUCKET_SECONDS", "15")
    monkeypatch.setenv("ANOMALY_MIN_BUCKETS", "8")
    monkeypatch.setenv("ANOMALY_ZSCORE_THRESHOLD", "2.5")
    monkeypatch.setenv("ANOMALY_ZERO_BASELINE_MIN_COUNT", "12")
    monkeypatch.setenv("ANOMALY_FLAT_MULTIPLIER", "3.0")

    loaded = GatewaySettings()
    assert loaded.mqtt_enabled is True
    assert loaded.mqtt_broker_host == "mqtt.internal"
    assert loaded.mqtt_broker_port == 1884
    assert loaded.mqtt_broker_user == "gw_prod"
    assert loaded.mqtt_broker_password.get_secret_value() == "UltraSecretMqttPass!42"
    assert "UltraSecretMqttPass!42" not in f"{loaded!r}\n{loaded!s}"
    assert loaded.anomaly_window == "15m"
    assert loaded.anomaly_bucket_seconds == 15
    assert loaded.anomaly_min_buckets == 8
    assert loaded.anomaly_zscore_threshold == 2.5
    assert loaded.anomaly_zero_baseline_min_count == 12
    assert loaded.anomaly_flat_multiplier == 3.0

    with pytest.raises(ValidationError):
        GatewaySettings(anomaly_window="1m", anomaly_bucket_seconds=45)


def test_settings_validate_anomaly_min_buckets_against_window_geometry():
    with pytest.raises(ValidationError):
        GatewaySettings(
            anomaly_window="1m",
            anomaly_bucket_seconds=10,
            anomaly_min_buckets=6,
        )

    boundary = GatewaySettings(
        anomaly_window="1m",
        anomaly_bucket_seconds=10,
        anomaly_min_buckets=5,
    )
    assert boundary.anomaly_window == "1m"
    assert boundary.anomaly_bucket_seconds == 10
    assert boundary.anomaly_min_buckets == 5


def test_broker_acl_entrypoint_and_compose_include_gateway_user():
    acl = (REPO_ROOT / "deployments" / "docker" / "mosquitto.acl").read_text(
        encoding="utf-8"
    )
    assert "user gateway_user\ntopic read dsm/prod/#" in acl

    entrypoint = (
        REPO_ROOT / "deployments" / "docker" / "entrypoint-broker.sh"
    ).read_text(encoding="utf-8")
    assert 'add_user "${MQTT_GATEWAY_USER:-gateway_user}"' in entrypoint

    compose = (REPO_ROOT / "deployments" / "docker-compose.yml").read_text(
        encoding="utf-8"
    )
    for var in (
        "MQTT_GATEWAY_USER",
        "MQTT_GATEWAY_PASSWORD",
        "MQTT_BROKER_USER",
        "MQTT_BROKER_PASSWORD",
        "MQTT_ENABLED",
        "ANOMALY_WINDOW",
        "ANOMALY_BUCKET_SECONDS",
        "ANOMALY_MIN_BUCKETS",
        "ANOMALY_ZSCORE_THRESHOLD",
        "ANOMALY_ZERO_BASELINE_MIN_COUNT",
        "ANOMALY_FLAT_MULTIPLIER",
    ):
        assert var in compose

    for env_path in (
        REPO_ROOT / ".env.example",
        REPO_ROOT / "deployments" / ".env.example",
    ):
        content = env_path.read_text(encoding="utf-8")
        for var in (
            "MQTT_GATEWAY_USER",
            "MQTT_GATEWAY_PASSWORD",
            "MQTT_ENABLED",
            "ANOMALY_WINDOW",
            "ANOMALY_BUCKET_SECONDS",
            "ANOMALY_MIN_BUCKETS",
            "ANOMALY_ZSCORE_THRESHOLD",
            "ANOMALY_ZERO_BASELINE_MIN_COUNT",
            "ANOMALY_FLAT_MULTIPLIER",
        ):
            assert var in content
