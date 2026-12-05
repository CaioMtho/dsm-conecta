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
