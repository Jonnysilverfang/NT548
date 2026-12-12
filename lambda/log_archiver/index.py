import base64
import datetime
import gzip
import json
import os
import re
import uuid

import boto3

s3_client = boto3.client("s3")
ARCHIVE_BUCKET = os.environ["ARCHIVE_BUCKET"]
ENVIRONMENT = os.environ.get("ENVIRONMENT", "prod")
SAFE_SEGMENT_RE = re.compile(r"[^a-zA-Z0-9_-]+")


def _extract_service(log_group: str) -> str:
    segment = (log_group or "unknown").rstrip("/").split("/")[-1]
    cleaned = SAFE_SEGMENT_RE.sub("-", segment).strip("-")
    return cleaned or "unknown"


def _format_record(log_group: str, log_stream: str, log_event: dict) -> dict:
    raw_message = (log_event.get("message") or "").strip()
    ts_ms = log_event.get("timestamp")
    iso_ts = (
        datetime.datetime.fromtimestamp(ts_ms / 1000.0, tz=datetime.timezone.utc).isoformat()
        if isinstance(ts_ms, (int, float))
        else datetime.datetime.now(datetime.timezone.utc).isoformat()
    )

    record = {
        "@timestamp": iso_ts,
        "log_group": log_group,
        "log_stream": log_stream,
        "event_id": log_event.get("id"),
    }

    try:
        parsed = json.loads(raw_message)
        if isinstance(parsed, dict):
            record.update(parsed)
        else:
            record["message"] = raw_message
    except (ValueError, TypeError):
        record["message"] = raw_message

    return record


def lambda_handler(event, context):
    encoded = event.get("awslogs", {}).get("data")
    if not encoded:
        return {"status": "ignored", "reason": "missing awslogs.data"}

    payload = json.loads(gzip.decompress(base64.b64decode(encoded)).decode("utf-8"))
    if payload.get("messageType") != "DATA_MESSAGE":
        return {"status": "ignored", "messageType": payload.get("messageType")}

    log_group = payload.get("logGroup", "")
    log_stream = payload.get("logStream", "")
    log_events = payload.get("logEvents", [])
    if not log_events:
        return {"status": "ignored", "reason": "empty logEvents"}

    service = _extract_service(log_group)
    first_ts_ms = log_events[0].get("timestamp")
    partition_dt = (
        datetime.datetime.fromtimestamp(first_ts_ms / 1000.0, tz=datetime.timezone.utc)
        if isinstance(first_ts_ms, (int, float))
        else datetime.datetime.now(datetime.timezone.utc)
    )

    lines = [
        json.dumps(_format_record(log_group, log_stream, item), ensure_ascii=False)
        for item in log_events
    ]
    compressed = gzip.compress(("\n".join(lines) + "\n").encode("utf-8"))

    req_id = getattr(context, "aws_request_id", None) or uuid.uuid4().hex
    key = (
        f"logs/env={ENVIRONMENT}/service={service}/"
        f"year={partition_dt:%Y}/month={partition_dt:%m}/day={partition_dt:%d}/hour={partition_dt:%H}/"
        f"{req_id}.jsonl.gz"
    )

    s3_client.put_object(
        Bucket=ARCHIVE_BUCKET,
        Key=key,
        Body=compressed,
        ContentType="application/x-ndjson",
        ContentEncoding="gzip",
    )

    return {
        "status": "archived",
        "bucket": ARCHIVE_BUCKET,
        "key": key,
        "records": len(lines),
    }
