from typing import Literal

from pydantic import EmailStr, Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

DEV_DEFAULT_JWT_SECRET = "dev-insecure-change-me-min-32-bytes"
DEV_DEFAULT_ADMIN_PASSWORD = "Admin@DSM2026"


class GatewaySettings(BaseSettings):
    model_config = SettingsConfigDict(extra="ignore")

    environment: Literal["development", "test", "production"] = "development"
    database_url: SecretStr = Field(
        default=SecretStr("postgresql://dsm_user:dsm_password@db:5432/dsm_conecta"),
        repr=False,
    )
    jwt_secret: SecretStr = Field(
        default=SecretStr(DEV_DEFAULT_JWT_SECRET),
        repr=False,
    )
    jwt_algorithm: Literal["HS256"] = "HS256"
    jwt_access_token_expire_minutes: int = Field(default=60, gt=0)
    admin_initial_email: EmailStr = "coordenacao@fatec.sp.gov.br"
    admin_initial_password: SecretStr = Field(
        default=SecretStr(DEV_DEFAULT_ADMIN_PASSWORD),
        repr=False,
    )
    admin_initial_name: str = Field(
        default="Coordenação DSM", min_length=1, max_length=120
    )
    cors_allowed_origins: str = (
        "http://localhost:8080,http://localhost:3000,http://localhost"
    )
    require_https_admin: bool = False
    mqtt_enabled: bool = False
    mqtt_broker_host: str = "broker"
    mqtt_broker_port: int = Field(default=1883, ge=1, le=65535)
    mqtt_broker_user: str = "gateway_user"
    mqtt_broker_password: SecretStr = Field(
        default=SecretStr("gateway_pass_dev"),
        repr=False,
    )
    mqtt_topic: str = "dsm/prod/#"
    mqtt_qos: Literal[0, 1, 2] = 1
    anomaly_window: Literal["1m", "5m", "15m", "60m"] = "5m"
    anomaly_bucket_seconds: int = Field(default=10, gt=0)
    anomaly_min_buckets: int = Field(default=6, ge=1)
    anomaly_zscore_threshold: float = Field(default=2.0, gt=0)
    anomaly_zero_baseline_min_count: int = Field(default=10, ge=1)
    anomaly_flat_multiplier: float = Field(default=2.0, gt=0)
    ws_coalesce_ms: int = Field(default=250, ge=0)
    ws_heartbeat_seconds: float = Field(default=30.0, gt=0)
    ws_send_timeout_seconds: float = Field(default=2.0, gt=0)
    metrics_max_rows: int = Field(default=10_000, gt=0)

    @field_validator("database_url")
    @classmethod
    def _validate_database_url(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value().strip()
        if not raw.startswith(("postgresql://", "postgres://")):
            raise ValueError(
                "DATABASE_URL deve iniciar com postgresql:// ou postgres://."
            )
        return SecretStr(raw)

    @field_validator("jwt_secret")
    @classmethod
    def _validate_jwt_secret(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value()
        if len(raw) < 32 or not raw.strip():
            raise ValueError(
                "JWT_SECRET deve conter pelo menos 32 caracteres não vazios."
            )
        return value

    @field_validator("admin_initial_password")
    @classmethod
    def _validate_admin_initial_password(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value()
        if len(raw) < 8 or not raw.strip():
            raise ValueError(
                "ADMIN_INITIAL_PASSWORD deve conter pelo menos 8 caracteres não vazios."
            )
        return value

    @field_validator("admin_initial_name", mode="before")
    @classmethod
    def _strip_admin_initial_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("cors_allowed_origins")
    @classmethod
    def _validate_cors_origins(cls, value: str) -> str:
        origins = [origin.strip() for origin in value.split(",") if origin.strip()]
        if "*" in origins:
            raise ValueError(
                "CORS_ALLOWED_ORIGINS não permite wildcard '*' com credenciais habilitadas."
            )
        return value

    @model_validator(mode="after")
    def _validate_anomaly_bucket_geometry(self) -> "GatewaySettings":
        window_seconds = {"1m": 60, "5m": 300, "15m": 900, "60m": 3600}[
            self.anomaly_window
        ]
        total_buckets = window_seconds // self.anomaly_bucket_seconds
        if total_buckets < 2:
            raise ValueError(
                "ANOMALY_BUCKET_SECONDS deve permitir ao menos 2 buckets na ANOMALY_WINDOW."
            )
        max_baseline_buckets = total_buckets - 1
        if self.anomaly_min_buckets > max_baseline_buckets:
            raise ValueError(
                f"ANOMALY_MIN_BUCKETS ({self.anomaly_min_buckets}) não pode exceder "
                f"o máximo de buckets de baseline disponíveis ({max_baseline_buckets}) "
                f"para ANOMALY_WINDOW={self.anomaly_window!r} e "
                f"ANOMALY_BUCKET_SECONDS={self.anomaly_bucket_seconds}."
            )
        return self

    @model_validator(mode="after")
    def _reject_dev_secrets_in_hardened_mode(self) -> "GatewaySettings":
        if self.require_https_admin or self.environment == "production":
            if self.jwt_secret.get_secret_value() == DEV_DEFAULT_JWT_SECRET:
                raise ValueError(
                    "JWT_SECRET padrão de desenvolvimento não é permitido em produção/HTTPS."
                )
            if (
                self.admin_initial_password.get_secret_value()
                == DEV_DEFAULT_ADMIN_PASSWORD
            ):
                raise ValueError(
                    "ADMIN_INITIAL_PASSWORD padrão de desenvolvimento não é permitido em produção/HTTPS."
                )
        return self

    @property
    def cors_origins(self) -> list[str]:
        return [
            origin.strip()
            for origin in self.cors_allowed_origins.split(",")
            if origin.strip()
        ]

    @property
    def cors_origin_regex(self) -> str | None:
        if self.environment == "development" and not self.require_https_admin:
            return r"^http://(localhost|127\.0\.0\.1)(:\d+)?$"
        return None
