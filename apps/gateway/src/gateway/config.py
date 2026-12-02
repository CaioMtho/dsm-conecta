from typing import Literal

from pydantic import EmailStr, Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class GatewaySettings(BaseSettings):
    model_config = SettingsConfigDict(extra="ignore")

    database_url: SecretStr = Field(
        default=SecretStr("postgresql://dsm_user:dsm_password@db:5432/dsm_conecta"),
        repr=False,
    )
    jwt_secret: SecretStr = Field(
        default=SecretStr("dev-insecure-change-me-min-32-bytes"),
        repr=False,
    )
    jwt_algorithm: Literal["HS256"] = "HS256"
    jwt_access_token_expire_minutes: int = Field(default=60, gt=0)
    admin_initial_email: EmailStr = "coordenacao@fatec.sp.gov.br"
    admin_initial_password: SecretStr = Field(
        default=SecretStr("Admin@DSM2026"),
        repr=False,
    )
    admin_initial_name: str = Field(default="Coordenação DSM", min_length=1, max_length=120)
    cors_allowed_origins: str = (
        "http://localhost:8080,http://localhost:3000,http://localhost"
    )
    require_https_admin: bool = False

    @field_validator("database_url")
    @classmethod
    def _validate_database_url(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value().strip()
        if not raw.startswith(("postgresql://", "postgres://")):
            raise ValueError("DATABASE_URL deve iniciar com postgresql:// ou postgres://.")
        return SecretStr(raw)

    @field_validator("jwt_secret")
    @classmethod
    def _validate_jwt_secret(cls, value: SecretStr) -> SecretStr:
        if len(value.get_secret_value()) < 32:
            raise ValueError("JWT_SECRET deve conter pelo menos 32 caracteres.")
        return value

    @field_validator("admin_initial_password")
    @classmethod
    def _validate_admin_initial_password(cls, value: SecretStr) -> SecretStr:
        if len(value.get_secret_value()) < 8:
            raise ValueError("ADMIN_INITIAL_PASSWORD deve conter pelo menos 8 caracteres.")
        return value

    @property
    def cors_origins(self) -> list[str]:
        return [
            origin.strip()
            for origin in self.cors_allowed_origins.split(",")
            if origin.strip()
        ]
