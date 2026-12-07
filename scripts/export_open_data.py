from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import re
import sys
import urllib.parse
import urllib.request
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

EXPECTED_CSV_HEADERS = [
    "bucket",
    "category",
    "source",
    "screen_name",
    "event_ref_id",
    "quiz_profile",
    "event_count",
    "visitor_count_sum",
    "avg_duration_seconds",
]

FORBIDDEN_PII_FIELDS = {
    "session_id",
    "event_id",
    "ip",
    "ip_address",
    "email",
    "sender_email",
    "sender_name",
    "user_agent",
    "password",
    "password_hash",
    "cpf",
}

MIN_GROUP_SIZE_RN08 = 10
UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
    re.IGNORECASE,
)


def audit_csv_dataset(csv_text: str) -> dict[str, Any]:
    reader = csv.DictReader(io.StringIO(csv_text))
    headers = reader.fieldnames or []

    forbidden_found = set(headers) & FORBIDDEN_PII_FIELDS
    if forbidden_found:
        raise ValueError(
            f"Violação RNF16: colunas proibidas encontradas no CSV: {sorted(forbidden_found)}"
        )
    if headers != EXPECTED_CSV_HEADERS:
        raise ValueError(
            f"Violação RNF03: cabeçalho CSV divergente. Esperado={EXPECTED_CSV_HEADERS}, obtido={headers}"
        )

    row_count = 0
    min_event_count: int | None = None
    total_events = 0
    categories: set[str] = set()
    sources: set[str] = set()

    for idx, row in enumerate(reader, start=2):
        count = int(row["event_count"])
        if count < MIN_GROUP_SIZE_RN08:
            raise ValueError(
                f"Violação RN08 na linha {idx} do CSV: event_count={count} < {MIN_GROUP_SIZE_RN08}"
            )
        if UUID_RE.match((row.get("screen_name") or "").strip()):
            raise ValueError(
                f"Violação RNF16 na linha {idx} do CSV: UUID inesperado em screen_name"
            )
        row_count += 1
        total_events += count
        min_event_count = count if min_event_count is None else min(min_event_count, count)
        if row["category"]:
            categories.add(row["category"])
        if row["source"]:
            sources.add(row["source"])

    return {
        "row_count": row_count,
        "min_event_count": min_event_count,
        "total_events": total_events,
        "categories": sorted(categories),
        "sources": sorted(sources),
    }


def audit_json_dataset(payload: dict[str, Any]) -> dict[str, Any]:
    if not isinstance(payload, dict):
        raise TypeError("Violação RNF03: payload JSON deve ser um objeto")

    if payload.get("public_only") is not True:
        raise ValueError("Violação RN08/RNF16: campo public_only deve ser true")

    policy = payload.get("privacy_policy") or {}
    if policy.get("min_group_size", 0) < MIN_GROUP_SIZE_RN08 or policy.get("anonymized") is not True:
        raise ValueError(
            f"Violação RN08/RNF16: privacy_policy inválida no JSON: {policy}"
        )

    items = payload.get("items")
    if not isinstance(items, list):
        raise TypeError("Violação RNF03: campo items ausente ou inválido no JSON")

    row_count = 0
    min_event_count: int | None = None
    total_events = 0
    categories: set[str] = set()
    sources: set[str] = set()

    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            raise TypeError(f"Violação RNF03: item {idx} inválido no JSON")
        forbidden_found = set(item.keys()) & FORBIDDEN_PII_FIELDS
        if forbidden_found:
            raise ValueError(
                f"Violação RNF16 no item {idx} do JSON: campos proibidos {sorted(forbidden_found)}"
            )
        count = int(item["event_count"])
        if count < MIN_GROUP_SIZE_RN08:
            raise ValueError(
                f"Violação RN08 no item {idx} do JSON: event_count={count} < {MIN_GROUP_SIZE_RN08}"
            )
        if UUID_RE.match(str(item.get("screen_name") or "").strip()):
            raise ValueError(
                f"Violação RNF16 no item {idx} do JSON: UUID inesperado em screen_name"
            )
        row_count += 1
        total_events += count
        min_event_count = count if min_event_count is None else min(min_event_count, count)
        if item.get("category"):
            categories.add(str(item["category"]))
        if item.get("source"):
            sources.add(str(item["source"]))

    return {
        "row_count": row_count,
        "min_event_count": min_event_count,
        "total_events": total_events,
        "categories": sorted(categories),
        "sources": sorted(sources),
        "from": payload.get("from"),
        "to": payload.get("to"),
        "granularity": payload.get("granularity"),
    }


def _fetch_export(
    base_url: str,
    *,
    fmt: str,
    granularity: str,
    from_ts: str | None = None,
    to_ts: str | None = None,
    timeout: float = 30.0,
) -> bytes:
    params: dict[str, str] = {"format": fmt, "granularity": granularity}
    if from_ts:
        params["from"] = from_ts
    if to_ts:
        params["to"] = to_ts
    url = f"{base_url.rstrip('/')}/api/v1/metrics/public/export?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"Accept": "application/json, text/csv"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"Export falhou com HTTP {resp.status} em {url}")
        return resp.read()


def export_and_audit(
    *,
    base_url: str,
    output_dir: Path,
    granularities: tuple[str, ...] = ("day", "hour"),
    from_ts: str | None = None,
    to_ts: str | None = None,
    allow_empty: bool = False,
) -> dict[str, Any]:
    output_dir.mkdir(parents=True, exist_ok=True)
    files_manifest: list[dict[str, Any]] = []

    for granularity in granularities:
        csv_bytes = _fetch_export(
            base_url,
            fmt="csv",
            granularity=granularity,
            from_ts=from_ts,
            to_ts=to_ts,
        )
        csv_text = csv_bytes.decode("utf-8")
        csv_summary = audit_csv_dataset(csv_text)

        json_bytes = _fetch_export(
            base_url,
            fmt="json",
            granularity=granularity,
            from_ts=from_ts,
            to_ts=to_ts,
        )
        json_obj = json.loads(json_bytes.decode("utf-8"))
        json_summary = audit_json_dataset(json_obj)

        if (
            csv_summary["row_count"] != json_summary["row_count"]
            or csv_summary["total_events"] != json_summary["total_events"]
        ):
            raise ValueError(
                f"Divergência entre CSV e JSON para granularity={granularity}: "
                f"csv={csv_summary} vs json={json_summary}"
            )

        if not allow_empty and csv_summary["row_count"] == 0:
            raise ValueError(
                f"Exportação vazia para granularity={granularity} (nenhum grupo >= {MIN_GROUP_SIZE_RN08})"
            )

        csv_filename = f"dsm-conecta-dados-abertos-{granularity}.csv"
        json_filename = f"dsm-conecta-dados-abertos-{granularity}.json"
        formatted_json = (json.dumps(json_obj, indent=2, ensure_ascii=False) + "\n").encode(
            "utf-8"
        )

        (output_dir / csv_filename).write_bytes(csv_bytes)
        (output_dir / json_filename).write_bytes(formatted_json)

        files_manifest.append(
            {
                "filename": csv_filename,
                "format": "csv",
                "granularity": granularity,
                "sha256": hashlib.sha256(csv_bytes).hexdigest(),
                "size_bytes": len(csv_bytes),
                **csv_summary,
            }
        )
        files_manifest.append(
            {
                "filename": json_filename,
                "format": "json",
                "granularity": granularity,
                "sha256": hashlib.sha256(formatted_json).hexdigest(),
                "size_bytes": len(formatted_json),
                **json_summary,
            }
        )

    manifest = {
        "generated_at": datetime.now(UTC).isoformat(),
        "source_endpoint": f"{base_url.rstrip('/')}/api/v1/metrics/public/export",
        "license": "CC BY 4.0",
        "data_dictionary": "../data-dictionary.md",
        "compliance": {
            "RNF03_open_non_proprietary_formats": True,
            "RN08_min_group_size": MIN_GROUP_SIZE_RN08,
            "RNF16_zero_pii_or_session_ids": True,
        },
        "files": files_manifest,
    }
    (output_dir / "manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    return manifest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Exporta e audita conjuntos de dados abertos do DSM Conecta (RNF03, RN08, RNF16)."
    )
    parser.add_argument(
        "--base-url",
        default="http://localhost",
        help="URL base da API/Nginx (padrão: http://localhost)",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("docs/open-data/datasets"),
        help="Diretório de saída dos datasets versionados",
    )
    parser.add_argument(
        "--granularities",
        nargs="+",
        default=["day", "hour"],
        choices=["day", "hour"],
        help="Granularidades a exportar",
    )
    parser.add_argument("--from", dest="from_ts", default=None, help="Timestamp inicial ISO 8601 UTC")
    parser.add_argument("--to", dest="to_ts", default=None, help="Timestamp final ISO 8601 UTC")
    parser.add_argument(
        "--allow-empty",
        action="store_true",
        help="Permite exportação sem registros (útil em testes)",
    )
    args = parser.parse_args(argv)

    manifest = export_and_audit(
        base_url=args.base_url,
        output_dir=args.output_dir,
        granularities=tuple(args.granularities),
        from_ts=args.from_ts,
        to_ts=args.to_ts,
        allow_empty=args.allow_empty,
    )
    print(
        f"Exportação concluída e auditada (RN08 >= {MIN_GROUP_SIZE_RN08}, RNF16 OK): "
        f"{len(manifest['files'])} arquivos gravados em {args.output_dir}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
