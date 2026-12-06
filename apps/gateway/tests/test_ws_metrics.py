from __future__ import annotations

import asyncio
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import jwt
import pytest
from gateway.analytics import RealtimeAnalyticsEngine
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.main import create_app
from gateway.repositories.users_repo import AdminUserRecord
from gateway.schemas.auth import AdminUserCreate
from gateway.security import create_access_token
from gateway.services.auth_service import AuthService
from gateway.ws import MetricsWebSocketManager, build_public_snapshot
from gateway.ws.router import _close_policy_violation, _truncate_close_reason
from schemas import EventCategory, EventSource, TelemetryEvent
from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect


class _MemoryUsersRepo:
    def __init__(self) -> None:
        self._users: dict = {}

    async def get_by_email(self, email: str) -> AdminUserRecord | None:
        normalized = email.strip().lower()
        for user in self._users.values():
            if user.email == normalized:
                return user
        return None

    async def get_by_id(self, user_id) -> AdminUserRecord | None:
        return self._users.get(user_id)

    async def create_user(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
        role: str,
        is_active: bool = True,
    ) -> AdminUserRecord:
        now = datetime.now(UTC)
        record = AdminUserRecord(
            id=uuid4(),
            email=email.strip().lower(),
            name=name.strip(),
            password_hash=password_hash,
            role=role,
            is_active=is_active,
            created_at=now,
            updated_at=now,
        )
        self._users[record.id] = record
        return record

    async def update_user(self, user_id, **kwargs) -> AdminUserRecord | None:
        existing = self._users.get(user_id)
        if existing is None:
            return None
        updated = AdminUserRecord(
            id=existing.id,
            email=existing.email,
            name=kwargs.get("name", existing.name),
            password_hash=kwargs.get("password_hash", existing.password_hash),
            role=kwargs.get("role", existing.role),
            is_active=kwargs.get("is_active", existing.is_active),
            created_at=existing.created_at,
            updated_at=datetime.now(UTC),
        )
        self._users[user_id] = updated
        return updated

    async def seed_initial_admin(
        self, *, email: str, name: str, password_hash: str
    ) -> AdminUserRecord | None:
        if await self.get_by_email(email) is not None:
            return None
        return await self.create_user(
            email=email,
            name=name,
            password_hash=password_hash,
            role="coordenador",
            is_active=True,
        )


def _make_event(
    *,
    now: datetime | None = None,
    session_id: str | None = None,
    category: EventCategory = EventCategory.INTERACAO_TELA,
    payload: dict | None = None,
) -> TelemetryEvent:
    return TelemetryEvent(
        schema_version="1.0",
        timestamp=now or datetime.now(UTC),
        event_id=str(uuid4()),
        session_id=session_id or str(uuid4()),
        source=EventSource.APP_MOBILE,
        category=category,
        payload=payload if payload is not None else {"screen_name": "/projects"},
    )


def _build_ws_test_app(
    *,
    ws_coalesce_ms: int = 250,
    ws_heartbeat_seconds: float = 30.0,
    require_https_admin: bool = False,
    anomaly_min_buckets: int = 6,
    anomaly_zero_baseline_min_count: int = 10,
):
    settings = GatewaySettings(
        jwt_secret="test-secret-key-with-at-least-32-characters-long",
        admin_initial_password=(
            "HardenedPassword@2026" if require_https_admin else "Admin@DSM2026"
        ),
        require_https_admin=require_https_admin,
        ws_coalesce_ms=ws_coalesce_ms,
        ws_heartbeat_seconds=ws_heartbeat_seconds,
        anomaly_min_buckets=anomaly_min_buckets,
        anomaly_zero_baseline_min_count=anomaly_zero_baseline_min_count,
    )
    repo = _MemoryUsersRepo()
    auth_service = AuthService(users_repo=repo, settings=settings)
    app = create_app(settings=settings, init_db=False)
    app.dependency_overrides[get_auth_service] = lambda: auth_service
    return app, settings, auth_service, repo


def _seed_admin_and_editor(
    client: TestClient,
    auth_service: AuthService,
    repo: _MemoryUsersRepo,
    settings: GatewaySettings,
):
    assert client.portal is not None
    client.portal.call(auth_service.ensure_initial_admin)
    coord = client.portal.call(repo.get_by_email, settings.admin_initial_email)
    editor = client.portal.call(
        auth_service.create_user,
        AdminUserCreate(
            email="editor@fatec.sp.gov.br",
            name="Editor",
            password="Password@123",
            role="editor",
        ),
    )
    secret = settings.jwt_secret.get_secret_value()
    coord_token, _ = create_access_token(
        user_id=coord.id,
        email=coord.email,
        role=coord.role,
        secret=secret,
        expires_minutes=60,
    )
    editor_token, _ = create_access_token(
        user_id=editor.id,
        email=editor.email,
        role=editor.role,
        secret=secret,
        expires_minutes=60,
    )
    return coord_token, editor_token, editor.id


def test_ws_admin_rejects_missing_invalid_expired_inactive_and_bad_window():
    app, settings, auth_service, repo = _build_ws_test_app()

    with TestClient(app) as client:
        coord_token, editor_token, editor_id = _seed_admin_and_editor(
            client, auth_service, repo, settings
        )

        # Sem token -> 1008
        with (
            pytest.raises(WebSocketDisconnect) as exc_missing,
            client.websocket_connect("/api/v1/ws/metrics?window=5m") as ws,
        ):
            ws.receive_json()
        assert exc_missing.value.code == 1008

        # Token inválido -> 1008
        with (
            pytest.raises(WebSocketDisconnect) as exc_invalid,
            client.websocket_connect(
                "/api/v1/ws/metrics?window=5m&token=invalid.jwt.token"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_invalid.value.code == 1008

        # Token expirado -> 1008
        now = datetime.now(UTC)
        expired_token = jwt.encode(
            {
                "sub": str(uuid4()),
                "email": "coordenacao@fatec.sp.gov.br",
                "role": "coordenador",
                "iat": int((now - timedelta(hours=2)).timestamp()),
                "exp": int((now - timedelta(minutes=1)).timestamp()),
            },
            settings.jwt_secret.get_secret_value(),
            algorithm="HS256",
        )
        with (
            pytest.raises(WebSocketDisconnect) as exc_expired,
            client.websocket_connect(
                f"/api/v1/ws/metrics?window=5m&token={expired_token}"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_expired.value.code == 1008

        # Janela inválida -> 1008
        with (
            pytest.raises(WebSocketDisconnect) as exc_window,
            client.websocket_connect(
                f"/api/v1/ws/metrics?window=99m&token={coord_token}"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_window.value.code == 1008

        # Usuário inativo -> 1008
        assert client.portal is not None
        client.portal.call(lambda: repo.update_user(editor_id, is_active=False))
        with (
            pytest.raises(WebSocketDisconnect) as exc_inactive,
            client.websocket_connect(
                f"/api/v1/ws/metrics?window=5m&token={editor_token}"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_inactive.value.code == 1008

        # Public WS também rejeita janela inválida com 1008
        with (
            pytest.raises(WebSocketDisconnect) as exc_pub_window,
            client.websocket_connect("/api/v1/ws/public-metrics?window=2h") as ws,
        ):
            ws.receive_json()
        assert exc_pub_window.value.code == 1008


def test_ws_admin_accepts_query_token_and_authorization_header_and_sends_snapshot():
    app, settings, auth_service, repo = _build_ws_test_app()

    with TestClient(app) as client:
        coord_token, editor_token, _ = _seed_admin_and_editor(
            client, auth_service, repo, settings
        )

        # Via query token (coordenador)
        with client.websocket_connect(
            f"/api/v1/ws/metrics?window=15m&token={coord_token}"
        ) as ws:
            msg = ws.receive_json()
            assert msg["type"] == "snapshot"
            assert msg["window"] == "15m"
            assert "generated_at" in msg
            assert msg["data"]["window"] == "15m"
            assert msg["data"]["active_visitors"] == 0
            assert msg["data"]["total_events"] == 0

        # Via header Authorization: Bearer <JWT> (editor)
        with client.websocket_connect(
            "/api/v1/ws/metrics?window=1m",
            headers={"Authorization": f"Bearer {editor_token}"},
        ) as ws:
            msg = ws.receive_json()
            assert msg["type"] == "snapshot"
            assert msg["window"] == "1m"
            assert msg["data"]["window"] == "1m"


def test_ws_admin_receives_coalesced_updates_and_immediate_anomaly_alert():
    app, settings, auth_service, repo = _build_ws_test_app(
        ws_coalesce_ms=250,
        anomaly_min_buckets=2,
        anomaly_zero_baseline_min_count=3,
    )

    with TestClient(app) as client:
        coord_token, _, _ = _seed_admin_and_editor(client, auth_service, repo, settings)
        assert client.portal is not None

        # Prepara baseline de 2 buckets zerados no passado recente (dentro de 5m)
        now = datetime.now(UTC)
        consumer = app.state.mqtt_consumer
        engine = app.state.analytics_engine
        engine._clock = lambda: now - timedelta(seconds=30)
        client.portal.call(
            consumer.handle_message,
            "dsm/prod/app/interacao/tela",
            _make_event(now=now - timedelta(seconds=30)).model_dump_json(),
        )
        engine._clock = lambda: now

        with client.websocket_connect(
            f"/api/v1/ws/metrics?window=5m&token={coord_token}"
        ) as ws:
            snap = ws.receive_json()
            assert snap["type"] == "snapshot"
            assert snap["data"]["total_events"] == 1

            # Envia rajada de 3 eventos no bucket atual -> dispara anomalia no 3º evento
            for _ in range(3):
                client.portal.call(
                    consumer.handle_message,
                    "dsm/prod/app/interacao/tela",
                    _make_event(now=now).model_dump_json(),
                )

            received = [ws.receive_json(), ws.receive_json()]
            msg_types = [m["type"] for m in received]
            assert "anomaly_alert" in msg_types
            assert "metrics_update" in msg_types

            alert_msg = next(m for m in received if m["type"] == "anomaly_alert")
            assert alert_msg["alert"]["reason"] == "zscore_exceeded"
            assert alert_msg["alert"]["current_count"] >= 2

            # Aguarda flush coalescido final para refletir todos os 4 eventos
            final_update = ws.receive_json()
            assert final_update["type"] == "metrics_update"
            assert final_update["data"]["total_events"] == 4


def test_ws_public_applies_rn08_suppression_and_omits_anomaly_alert():
    app, _settings, _auth_service, _ = _build_ws_test_app(
        ws_coalesce_ms=20,
        anomaly_min_buckets=2,
        anomaly_zero_baseline_min_count=3,
    )

    with TestClient(app) as client:
        assert client.portal is not None
        now = datetime.now(UTC)
        consumer = app.state.mqtt_consumer
        engine = app.state.analytics_engine
        engine._clock = lambda: now - timedelta(seconds=30)
        client.portal.call(
            consumer.handle_message,
            "dsm/prod/app/interacao/tela",
            _make_event(
                now=now - timedelta(seconds=30),
                payload={"screen_name": "/about"},
            ).model_dump_json(),
        )
        engine._clock = lambda: now

        # Envia 9 sessões distintas em /projects (< 10) e 3 checkins (< 10) e 4 quiz (< 10)
        event_uuid = str(uuid4())
        for i in range(8):
            client.portal.call(
                consumer.handle_message,
                "dsm/prod/app/interacao/tela",
                _make_event(
                    now=now,
                    session_id=str(uuid4()),
                    payload={"screen_name": "/projects"},
                ).model_dump_json(),
            )
        for _ in range(3):
            client.portal.call(
                consumer.handle_message,
                "dsm/prod/app/presenca/evento",
                _make_event(
                    now=now,
                    session_id=str(uuid4()),
                    category=EventCategory.PRESENCA_EVENTO,
                    payload={"event_id": event_uuid},
                ).model_dump_json(),
            )

        with client.websocket_connect("/api/v1/ws/public-metrics?window=5m") as ws:
            snap = ws.receive_json()
            assert snap["type"] == "snapshot"
            data = snap["data"]
            assert data["suppressed_below_threshold"] is False
            assert data["active_visitors"] >= 10
            # /projects teve 8 (< 10) e /about teve 1 (< 10) -> ambos ocultados
            assert data["top_contents"] == []
            # event_uuid teve 3 (< 10) -> ocultado
            assert data["event_checkins"] == {}
            assert "anomaly_status" not in data
            assert "recent_alerts" not in data

            # Completa 10 acessos em /projects -> deve aparecer no metrics_update
            for _ in range(2):
                client.portal.call(
                    consumer.handle_message,
                    "dsm/prod/app/interacao/tela",
                    _make_event(
                        now=now,
                        payload={"screen_name": "/projects"},
                    ).model_dump_json(),
                )

            # Não deve receber anomaly_alert no canal público; apenas metrics_update
            update = ws.receive_json()
            assert update["type"] == "metrics_update"
            if len(update["data"]["top_contents"]) == 0:
                update = ws.receive_json()
                assert update["type"] == "metrics_update"
            assert update["data"]["top_contents"] == [
                {"screen_name": "/projects", "access_count": 10}
            ]


def test_ws_heartbeat_sends_frame_and_removes_broken_connections():
    async def _run():
        now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
        engine = RealtimeAnalyticsEngine(clock=lambda: now)
        manager = MetricsWebSocketManager(
            engine=engine,
            coalesce_interval_seconds=0.02,
            heartbeat_interval_seconds=0.05,
            clock=lambda: now,
        )

        class FakeWS:
            def __init__(self, *, fail_after: int | None = None) -> None:
                self.sent: list[dict] = []
                self.fail_after = fail_after

            async def send_json(self, payload: dict) -> None:
                if self.fail_after is not None and len(self.sent) >= self.fail_after:
                    raise RuntimeError("socket closed")
                self.sent.append(payload)

        healthy_ws = FakeWS()
        broken_ws = FakeWS(fail_after=1)

        await manager.start()
        try:
            c1 = await manager.connect(healthy_ws, window="5m", is_public=False)
            await manager.connect(broken_ws, window="5m", is_public=True)
            assert manager.active_connections_count == 2

            await asyncio.sleep(0.14)

            heartbeats = [m for m in healthy_ws.sent if m["type"] == "heartbeat"]
            assert len(heartbeats) >= 1
            assert "generated_at" in heartbeats[0]
            # Conexão com falha deve ter sido removida pelo heartbeat
            assert manager.active_connections_count == 1

            await manager.disconnect(c1)
            assert manager.active_connections_count == 0
        finally:
            await manager.stop()

    asyncio.run(_run())


def test_ws_coalescing_limits_sends_to_at_most_one_per_250ms():
    async def _run():
        now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
        engine = RealtimeAnalyticsEngine(clock=lambda: now)
        manager = MetricsWebSocketManager(
            engine=engine,
            coalesce_interval_seconds=0.25,
            heartbeat_interval_seconds=30.0,
            clock=lambda: now,
        )

        class FakeWS:
            def __init__(self) -> None:
                self.sent: list[dict] = []

            async def send_json(self, payload: dict) -> None:
                self.sent.append(payload)

        ws = FakeWS()
        await manager.start()
        try:
            await manager.connect(ws, window="5m", is_public=False)
            assert len(ws.sent) == 1
            assert ws.sent[0]["type"] == "snapshot"

            # Dispara 10 eventos seguidos em < 20ms
            for _ in range(10):
                ev = _make_event(now=now)
                engine.ingest(ev)
                await manager.on_analytics_event(ev, None)

            # Imediatamente após o burst, no máximo 1 metrics_update foi enviado
            updates_before = [m for m in ws.sent if m["type"] == "metrics_update"]
            assert len(updates_before) == 1

            # Após a janela de 250ms, exatamente 1 flush coalescido é entregue com total_events == 10
            await asyncio.sleep(0.32)
            updates_after = [m for m in ws.sent if m["type"] == "metrics_update"]
            assert len(updates_after) == 2
            assert updates_after[-1]["data"]["total_events"] == 10
        finally:
            await manager.stop()

    asyncio.run(_run())


def test_build_public_snapshot_suppresses_below_10_and_preserves_10_or_more():
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)

    # 9 visitantes distintos (< 10)
    for idx in range(9):
        engine.ingest(
            _make_event(
                now=now,
                session_id=str(uuid4()),
                payload={"screen_name": "/home" if idx < 5 else "/faq"},
            )
        )

    low_pub = build_public_snapshot(engine.get_snapshot("5m"))
    assert low_pub.active_visitors is None
    assert low_pub.suppressed_below_threshold is True
    assert low_pub.total_events is None
    assert low_pub.top_contents == []
    assert low_pub.event_checkins == {}
    assert low_pub.quiz_distribution == {}

    # Adiciona mais 10 sessões em /projects e 10 quiz frontend_mobile
    for _ in range(10):
        engine.ingest(
            _make_event(
                now=now,
                session_id=str(uuid4()),
                payload={"screen_name": "/projects"},
            )
        )
        engine.ingest(
            _make_event(
                now=now,
                session_id=str(uuid4()),
                category=EventCategory.QUESTIONARIO_VOCACIONAL,
                payload={"dominant_profile": "frontend_mobile"},
            )
        )
    # Adiciona 3 quiz backend_dados (< 10) -> deve ser suprimido
    for _ in range(3):
        engine.ingest(
            _make_event(
                now=now,
                session_id=str(uuid4()),
                category=EventCategory.QUESTIONARIO_VOCACIONAL,
                payload={"dominant_profile": "backend_dados"},
            )
        )

    high_pub = build_public_snapshot(engine.get_snapshot("5m"))
    assert high_pub.suppressed_below_threshold is False
    assert high_pub.active_visitors == 32
    assert high_pub.top_contents[0].screen_name == "/projects"
    assert high_pub.top_contents[0].access_count == 10
    assert "backend_dados" not in high_pub.quiz_distribution
    assert high_pub.quiz_distribution["frontend_mobile"].count == 10
    assert high_pub.quiz_distribution["frontend_mobile"].percentage == 100.0


def test_ws_coalescing_prevents_concurrent_sends_and_clears_flush_task():
    async def _run():
        now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
        engine = RealtimeAnalyticsEngine(clock=lambda: now)
        manager = MetricsWebSocketManager(
            engine=engine,
            coalesce_interval_seconds=0.1,
            heartbeat_interval_seconds=30.0,
            clock=lambda: now,
        )

        class SlowWS:
            def __init__(self) -> None:
                self.sent: list[dict] = []
                self.in_send = 0
                self.max_concurrent_sends = 0

            async def send_json(self, payload: dict) -> None:
                self.in_send += 1
                self.max_concurrent_sends = max(self.max_concurrent_sends, self.in_send)
                try:
                    if payload.get("type") == "metrics_update":
                        await asyncio.sleep(0.05)
                    self.sent.append(payload)
                finally:
                    self.in_send -= 1

        ws = SlowWS()
        await manager.start()
        try:
            client = await manager.connect(ws, window="5m", is_public=False)

            ev1 = _make_event(now=now)
            engine.ingest(ev1)
            t1 = asyncio.create_task(manager.on_analytics_event(ev1, None))
            await asyncio.sleep(0.01)

            # Evento chega enquanto o primeiro envio ainda está em voo
            ev2 = _make_event(now=now)
            engine.ingest(ev2)
            t2 = asyncio.create_task(manager.on_analytics_event(ev2, None))
            await asyncio.gather(t1, t2)

            assert ws.max_concurrent_sends == 1
            await asyncio.sleep(0.22)
            updates = [m for m in ws.sent if m["type"] == "metrics_update"]
            assert len(updates) == 2
            assert updates[-1]["data"]["total_events"] == 2
            assert client.flush_task is None
        finally:
            await manager.stop()

    asyncio.run(_run())


def test_ws_parallel_broadcast_times_out_stalled_client_and_reuses_cached_payload(
    monkeypatch: pytest.MonkeyPatch,
):
    async def _run():
        now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
        engine = RealtimeAnalyticsEngine(clock=lambda: now)
        manager = MetricsWebSocketManager(
            engine=engine,
            coalesce_interval_seconds=0.05,
            heartbeat_interval_seconds=30.0,
            send_timeout_seconds=0.05,
            clock=lambda: now,
        )

        snapshot_calls = 0
        original_get_snapshot = engine.get_snapshot

        def counting_get_snapshot(window: str = "5m", *, top_limit: int = 10):
            nonlocal snapshot_calls
            snapshot_calls += 1
            return original_get_snapshot(window, top_limit=top_limit)

        monkeypatch.setattr(engine, "get_snapshot", counting_get_snapshot)

        class FastWS:
            def __init__(self) -> None:
                self.sent: list[dict] = []

            async def send_json(self, payload: dict) -> None:
                self.sent.append(payload)

        class StalledAfterSnapshotWS:
            def __init__(self) -> None:
                self.sent: list[dict] = []

            async def send_json(self, payload: dict) -> None:
                if payload.get("type") == "snapshot":
                    self.sent.append(payload)
                    return
                await asyncio.sleep(1.0)

        fast1 = FastWS()
        fast2 = FastWS()
        stalled = StalledAfterSnapshotWS()

        await manager.start()
        try:
            await manager.connect(fast1, window="5m", is_public=False)
            await manager.connect(fast2, window="5m", is_public=False)
            await manager.connect(stalled, window="5m", is_public=False)
            assert manager.active_connections_count == 3

            snapshot_calls = 0
            ev = _make_event(now=now)
            engine.ingest(ev)
            await manager.on_analytics_event(ev, None)

            # Dois clientes com mesma chave (window, top_limit, is_public) + 1 stalled compartilham cache
            assert snapshot_calls == 1
            assert manager.active_connections_count == 2
            assert len([m for m in fast1.sent if m["type"] == "metrics_update"]) == 1
            assert len([m for m in fast2.sent if m["type"] == "metrics_update"]) == 1
        finally:
            await manager.stop()

    asyncio.run(_run())


def test_ws_close_reason_truncates_to_123_utf8_bytes_and_suppresses_disconnect():
    long_utf8 = "Motivo inválido: " + ("çãéê" * 40)
    truncated = _truncate_close_reason(long_utf8)
    assert len(truncated.encode("utf-8")) <= 123

    async def _run():
        class DisconnectingWS:
            async def accept(self) -> None:
                return None

            async def close(self, *, code: int, reason: str) -> None:
                assert code == 1008
                assert len(reason.encode("utf-8")) <= 123
                raise WebSocketDisconnect(code=1008)

        await _close_policy_violation(DisconnectingWS(), long_utf8)  # type: ignore[arg-type]

        class BrokenAcceptWS:
            async def accept(self) -> None:
                raise RuntimeError("already closed")

            async def close(self, *, code: int, reason: str) -> None:
                raise AssertionError("não deve chamar close se accept falhou")

        await _close_policy_violation(BrokenAcceptWS(), "erro")  # type: ignore[arg-type]

    asyncio.run(_run())


def test_ws_edge_cases_https_enforcement_top_limit_role_and_public_suppressed_snapshot():
    # (a) require_https_admin=True rejeita ws:// (1008) e aceita X-Forwarded-Proto: https
    https_app, https_settings, https_auth, https_repo = _build_ws_test_app(
        require_https_admin=True
    )
    with TestClient(https_app) as client:
        coord_token, _, _ = _seed_admin_and_editor(
            client, https_auth, https_repo, https_settings
        )
        with (
            pytest.raises(WebSocketDisconnect) as exc_http_ws,
            client.websocket_connect(
                f"/api/v1/ws/metrics?window=5m&token={coord_token}"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_http_ws.value.code == 1008

        with client.websocket_connect(
            f"/api/v1/ws/metrics?window=5m&token={coord_token}",
            headers={"X-Forwarded-Proto": "https"},
        ) as ws:
            snap = ws.receive_json()
            assert snap["type"] == "snapshot"

    # (b) top_limit fora de 1..50 -> 1008, role sem permissão -> 1008
    # (c) public-metrics com active_visitors < 10 via ASGI -> null + suppressed_below_threshold: true
    app, settings, auth_service, repo = _build_ws_test_app()
    with TestClient(app) as client:
        coord_token, _, _ = _seed_admin_and_editor(client, auth_service, repo, settings)

        for bad_limit in (0, 51):
            with (
                pytest.raises(WebSocketDisconnect) as exc_limit,
                client.websocket_connect(
                    f"/api/v1/ws/metrics?window=5m&top_limit={bad_limit}&token={coord_token}"
                ) as ws,
            ):
                ws.receive_json()
            assert exc_limit.value.code == 1008

        visitor_user = client.portal.call(
            lambda: repo.create_user(
                email="visitor@fatec.sp.gov.br",
                name="Visitante",
                password_hash="hash",
                role="visitante",
            )
        )
        visitor_token, _ = create_access_token(
            user_id=visitor_user.id,
            email=visitor_user.email,
            role="visitante",
            secret=settings.jwt_secret.get_secret_value(),
            expires_minutes=60,
        )
        with (
            pytest.raises(WebSocketDisconnect) as exc_role,
            client.websocket_connect(
                f"/api/v1/ws/metrics?window=5m&token={visitor_token}"
            ) as ws,
        ):
            ws.receive_json()
        assert exc_role.value.code == 1008

        # Public WS com < 10 visitantes via ASGI
        now = datetime.now(UTC)
        consumer = app.state.mqtt_consumer
        for _ in range(4):
            client.portal.call(
                consumer.handle_message,
                "dsm/prod/app/interacao/tela",
                _make_event(now=now, session_id=str(uuid4())).model_dump_json(),
            )
        with client.websocket_connect("/api/v1/ws/public-metrics?window=5m") as ws:
            snap = ws.receive_json()
            assert snap["type"] == "snapshot"
            assert snap["data"]["active_visitors"] is None
            assert snap["data"]["suppressed_below_threshold"] is True
            assert snap["data"]["total_events"] is None
