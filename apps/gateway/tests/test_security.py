from datetime import UTC, datetime, timedelta
from uuid import uuid4

import jwt
import pytest
from gateway.errors import AppError
from gateway.security import (
    create_access_token,
    decode_access_token,
    get_dummy_password_hash,
    hash_password,
    hash_password_async,
    verify_password,
    verify_password_async,
)

SECRET = "unit-test-jwt-secret-key-with-more-than-32-bytes"


def test_hash_and_verify_password_uses_argon2id():
    hashed_a = hash_password("SenhaForte@2026")
    hashed_b = hash_password("SenhaForte@2026")

    assert hashed_a.startswith("$argon2id$v=19$m=19456,t=2,p=1$")
    assert hashed_a != "SenhaForte@2026"
    assert hashed_a != hashed_b
    assert verify_password("SenhaForte@2026", hashed_a) is True
    assert verify_password("SenhaErrada@2026", hashed_a) is False


async def test_async_hash_and_verify_password():
    hashed = await hash_password_async("SenhaAsync@2026")
    assert hashed.startswith("$argon2id$")
    assert await verify_password_async("SenhaAsync@2026", hashed) is True
    assert await verify_password_async("Errada", hashed) is False


def test_verify_password_handles_invalid_hash_gracefully():
    assert verify_password("qualquer-coisa", "not-a-valid-hash") is False
    assert verify_password("qualquer-coisa", "") is False


def test_dummy_password_hash_is_valid_argon2id():
    dummy = get_dummy_password_hash()
    assert dummy.startswith("$argon2id$")
    assert verify_password("wrong-password", dummy) is False


def test_create_and_decode_access_token_contains_required_claims():
    user_id = uuid4()
    token, expires_in = create_access_token(
        user_id=user_id,
        email="coordenacao@fatec.sp.gov.br",
        role="coordenador",
        secret=SECRET,
        expires_minutes=60,
    )

    assert expires_in == 3600
    payload = decode_access_token(token, secret=SECRET)
    assert payload["sub"] == str(user_id)
    assert payload["email"] == "coordenacao@fatec.sp.gov.br"
    assert payload["role"] == "coordenador"
    assert isinstance(payload["iat"], int)
    assert isinstance(payload["exp"], int)
    assert payload["exp"] - payload["iat"] == 3600


def test_decode_access_token_raises_token_expired():
    user_id = uuid4()
    now = datetime.now(UTC)
    expired_token = jwt.encode(
        {
            "sub": str(user_id),
            "email": "user@fatec.sp.gov.br",
            "role": "editor",
            "iat": int((now - timedelta(hours=2)).timestamp()),
            "exp": int((now - timedelta(minutes=5)).timestamp()),
        },
        SECRET,
        algorithm="HS256",
    )

    with pytest.raises(AppError) as exc_info:
        decode_access_token(expired_token, secret=SECRET)

    assert exc_info.value.status_code == 401
    assert exc_info.value.code == "token_expired"


def test_decode_access_token_raises_token_invalid_on_wrong_secret_or_malformed():
    user_id = uuid4()
    token, _ = create_access_token(
        user_id=user_id,
        email="editor@fatec.sp.gov.br",
        role="editor",
        secret=SECRET,
        expires_minutes=30,
    )

    with pytest.raises(AppError) as wrong_secret:
        decode_access_token(token, secret="another-secret-key-with-at-least-32-bytes")
    assert wrong_secret.value.status_code == 401
    assert wrong_secret.value.code == "token_invalid"

    with pytest.raises(AppError) as malformed:
        decode_access_token("not.a.jwt", secret=SECRET)
    assert malformed.value.status_code == 401
    assert malformed.value.code == "token_invalid"


def test_decode_access_token_rejects_missing_required_claims_or_invalid_sub():
    now = int(datetime.now(UTC).timestamp())
    missing_role_token = jwt.encode(
        {
            "sub": str(uuid4()),
            "email": "user@fatec.sp.gov.br",
            "iat": now,
            "exp": now + 600,
        },
        SECRET,
        algorithm="HS256",
    )
    with pytest.raises(AppError) as missing_claim:
        decode_access_token(missing_role_token, secret=SECRET)
    assert missing_claim.value.status_code == 401
    assert missing_claim.value.code == "token_invalid"

    invalid_sub_token = jwt.encode(
        {
            "sub": "not-a-uuid",
            "email": "user@fatec.sp.gov.br",
            "role": "editor",
            "iat": now,
            "exp": now + 600,
        },
        SECRET,
        algorithm="HS256",
    )
    with pytest.raises(AppError) as invalid_sub:
        decode_access_token(invalid_sub_token, secret=SECRET)
    assert invalid_sub.value.status_code == 401
    assert invalid_sub.value.code == "token_invalid"

    invalid_role_token = jwt.encode(
        {
            "sub": str(uuid4()),
            "email": "user@fatec.sp.gov.br",
            "role": "superadmin",
            "iat": now,
            "exp": now + 600,
        },
        SECRET,
        algorithm="HS256",
    )
    with pytest.raises(AppError) as invalid_role:
        decode_access_token(invalid_role_token, secret=SECRET)
    assert invalid_role.value.status_code == 401
    assert invalid_role.value.code == "token_invalid"

    hs512_secret = "k" * 64
    hs512_token = jwt.encode(
        {
            "sub": str(uuid4()),
            "email": "user@fatec.sp.gov.br",
            "role": "coordenador",
            "iat": now,
            "exp": now + 600,
        },
        hs512_secret,
        algorithm="HS512",
    )
    with pytest.raises(AppError) as wrong_alg:
        decode_access_token(hs512_token, secret=hs512_secret)
    assert wrong_alg.value.status_code == 401
    assert wrong_alg.value.code == "token_invalid"

    unsigned_token = jwt.encode(
        {
            "sub": str(uuid4()),
            "email": "user@fatec.sp.gov.br",
            "role": "coordenador",
            "iat": now,
            "exp": now + 600,
        },
        None,
        algorithm="none",
    )
    with pytest.raises(AppError) as none_alg:
        decode_access_token(unsigned_token, secret=SECRET)
    assert none_alg.value.status_code == 401
    assert none_alg.value.code == "token_invalid"
