from __future__ import annotations

from fastapi import FastAPI

from gateway.analytics.engine import (
    ALLOWED_WINDOWS,
    DEFAULT_DEDUP_CAPACITY,
    DEFAULT_TOP_LIMIT,
    DEFAULT_WINDOW,
    MAX_FUTURE_SKEW_SECONDS,
    MAX_RECENT_ALERTS,
    MAX_RETENTION_SECONDS,
    MAX_TOP_LIMIT,
    VALID_QUIZ_PROFILES,
    RealtimeAnalyticsEngine,
)
from gateway.analytics.models import (
    AnomalyAlert,
    AnomalyReason,
    AnomalyStatus,
    IngestResult,
    QuizProfileMetric,
    RealtimeSnapshot,
    TopContentItem,
)
from gateway.analytics.mqtt_consumer import (
    AnalyticsListener,
    MqttAnalyticsConsumer,
    MqttStatus,
)
from gateway.config import GatewaySettings


def configure_analytics(application: FastAPI, settings: GatewaySettings) -> None:
    engine = RealtimeAnalyticsEngine(
        anomaly_window=settings.anomaly_window,
        anomaly_bucket_seconds=settings.anomaly_bucket_seconds,
        anomaly_min_buckets=settings.anomaly_min_buckets,
        anomaly_zscore_threshold=settings.anomaly_zscore_threshold,
        anomaly_zero_baseline_min_count=settings.anomaly_zero_baseline_min_count,
        anomaly_flat_multiplier=settings.anomaly_flat_multiplier,
    )

    def _update_mqtt_status(status: MqttStatus) -> None:
        application.state.mqtt_status = status

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host=settings.mqtt_broker_host,
        port=settings.mqtt_broker_port,
        username=settings.mqtt_broker_user,
        password=settings.mqtt_broker_password.get_secret_value(),
        topic=settings.mqtt_topic,
        qos=settings.mqtt_qos,
        on_status_change=_update_mqtt_status,
    )

    from gateway.ws.manager import MetricsWebSocketManager

    ws_manager = MetricsWebSocketManager(
        engine=engine,
        coalesce_interval_seconds=settings.ws_coalesce_ms / 1000.0,
        heartbeat_interval_seconds=settings.ws_heartbeat_seconds,
        send_timeout_seconds=settings.ws_send_timeout_seconds,
    )
    consumer.add_listener(ws_manager.on_analytics_event)

    application.state.analytics_engine = engine
    application.state.mqtt_consumer = consumer
    application.state.ws_manager = ws_manager

    async def _start_ws_manager(app: FastAPI) -> None:
        await app.state.ws_manager.start()

    async def _stop_ws_manager(app: FastAPI) -> None:
        await app.state.ws_manager.stop()

    application.state.startup_hooks.append(_start_ws_manager)
    application.state.shutdown_hooks.append(_stop_ws_manager)

    if settings.mqtt_enabled:
        async def _start_mqtt_consumer(app: FastAPI) -> None:
            await app.state.mqtt_consumer.start()

        async def _stop_mqtt_consumer(app: FastAPI) -> None:
            await app.state.mqtt_consumer.stop()

        application.state.startup_hooks.append(_start_mqtt_consumer)
        application.state.shutdown_hooks.append(_stop_mqtt_consumer)


__all__ = [
    "ALLOWED_WINDOWS",
    "DEFAULT_DEDUP_CAPACITY",
    "DEFAULT_TOP_LIMIT",
    "DEFAULT_WINDOW",
    "MAX_FUTURE_SKEW_SECONDS",
    "MAX_RECENT_ALERTS",
    "MAX_RETENTION_SECONDS",
    "MAX_TOP_LIMIT",
    "VALID_QUIZ_PROFILES",
    "AnalyticsListener",
    "AnomalyAlert",
    "AnomalyReason",
    "AnomalyStatus",
    "IngestResult",
    "MqttAnalyticsConsumer",
    "MqttStatus",
    "QuizProfileMetric",
    "RealtimeAnalyticsEngine",
    "RealtimeSnapshot",
    "TopContentItem",
    "configure_analytics",
]
