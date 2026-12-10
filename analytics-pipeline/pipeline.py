"""
FitFlow Analytics Pipeline
Kafka consumer → ClickHouse writer.

Reads from the 'training-events' Kafka topic, transforms raw events,
and bulk-inserts into ClickHouse's training_events table.

Usage:
    python pipeline.py                     # production mode
    python pipeline.py --seed 5000         # seed with synthetic data then run
"""

import json
import os
import random
import sys
import time
import uuid
from datetime import datetime, timezone, timedelta
from typing import Any

import clickhouse_connect
from kafka import KafkaConsumer

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
CLICKHOUSE_HOST = os.getenv("CLICKHOUSE_HOST", "clickhouse")
CLICKHOUSE_PORT = int(os.getenv("CLICKHOUSE_PORT", "8123"))
CLICKHOUSE_USER = os.getenv("CLICKHOUSE_USER", "").strip()
CLICKHOUSE_PASSWORD = os.getenv("CLICKHOUSE_PASSWORD")
CLICKHOUSE_DB = os.getenv("CLICKHOUSE_DB", "fitflow")

KAFKA_BOOTSTRAP = os.getenv("KAFKA_BOOTSTRAP_SERVERS", "kafka:9092")
KAFKA_TOPIC = os.getenv("KAFKA_TOPIC", "training-events")

BATCH_SIZE = int(os.getenv("PIPELINE_BATCH_SIZE", "500"))
FLUSH_INTERVAL = int(os.getenv("PIPELINE_FLUSH_INTERVAL", "5"))  # seconds

# ---------------------------------------------------------------------------
# ClickHouse client
# ---------------------------------------------------------------------------
def get_ch_client():
    if not CLICKHOUSE_USER or not CLICKHOUSE_PASSWORD:
        raise RuntimeError("CLICKHOUSE_USER and CLICKHOUSE_PASSWORD must be provided through the secret configuration")
    return clickhouse_connect.get_client(
        host=CLICKHOUSE_HOST,
        port=CLICKHOUSE_PORT,
        username=CLICKHOUSE_USER,
        password=CLICKHOUSE_PASSWORD,
        database=CLICKHOUSE_DB,
        compress=True,
    )

# ---------------------------------------------------------------------------
# Event schema (matches training_events table)
# ---------------------------------------------------------------------------
EVENT_TYPES = [
    "workout_start", "workout_end", "exercise_done",
    "rep_done", "rest_end",
]
DEVICES = ["web", "ios", "android"]
EXERCISES = [
    "Bench Press", "Squat", "Deadlift", "Overhead Press",
    "Barbell Row", "Pull Up", "Dumbbell Curl", "Tricep Extension",
    "Lateral Raise", "Leg Press", "Romanian Deadlift",
    "Cable Fly", "Face Pull", "Hip Thrust", "Plank Hold",
]
COUNTRIES = ["US", "GB", "DE", "FR", "JP", "BR", "IN", "AU", "CA", "PL", ""]


def _make_event(seed: int | None = None) -> dict[str, Any]:
    """Generate a single training event (synthetic or from Kafka)."""
    now = datetime.now(timezone.utc)
    if seed is not None:
        now = now - timedelta(
            days=random.randint(0, 90),
            hours=random.randint(0, 23),
            minutes=random.randint(0, 59),
        )
    return {
        "event_id": seed if seed is not None else random.randint(1, 2**63),
        "event_ts": now.isoformat(),
        "user_id": random.randint(1, 5000),
        "session_id": str(uuid.uuid4()),
        "event_type": random.choice(EVENT_TYPES),
        "workout_id": random.randint(1, 100000),
        "exercise_name": random.choice(EXERCISES),
        "duration_ms": random.randint(500, 7200000),
        "calories": round(random.uniform(5, 800), 1),
        "sets": random.randint(1, 8),
        "reps": random.randint(1, 30),
        "weight_kg": round(random.uniform(0, 200), 1),
        "rpe": random.randint(1, 10),
        "device": random.choice(DEVICES),
        "metadata": {"source": "pipeline" + (f":{seed}" if seed else "")},
        "ip_country": random.choice(COUNTRIES),
    }


# ---------------------------------------------------------------------------
# Seed mode — generate synthetic data
# ---------------------------------------------------------------------------
def seed_data(ch, count: int):
    """Insert synthetic events into ClickHouse."""
    print(f"[seed] Generating {count} synthetic events ...")
    rows = [_make_event(i) for i in range(count)]
    ch.insert(
        "training_events",
        rows,
        column_names=[
            "event_id", "event_ts", "user_id", "session_id",
            "event_type", "workout_id", "exercise_name",
            "duration_ms", "calories", "sets", "reps",
            "weight_kg", "rpe", "device", "metadata", "ip_country",
        ],
    )
    print(f"[seed] Inserted {count} events.")


# ---------------------------------------------------------------------------
# Kafka consumer loop
# ---------------------------------------------------------------------------
def run_pipeline():
    ch = get_ch_client()

    consumer = KafkaConsumer(
        KAFKA_TOPIC,
        bootstrap_servers=KAFKA_BOOTSTRAP,
        auto_offset_reset="earliest",
        enable_auto_commit=False,
        group_id="fitflow-analytics-pipeline",
        value_deserializer=lambda v: json.loads(v.decode("utf-8")),
    )

    print(f"[pipeline] Connected to Kafka topic '{KAFKA_TOPIC}' @ {KAFKA_BOOTSTRAP}")
    print(f"[pipeline] ClickHouse → {CLICKHOUSE_HOST}:{CLICKHOUSE_PORT}/{CLICKHOUSE_DB}")
    print("[pipeline] Waiting for events (Ctrl-C to stop) ...")

    batch: list[dict] = []
    last_flush = time.monotonic()
    total = 0

    def flush_batch() -> None:
        nonlocal last_flush
        if not batch:
            return
        ch.insert(
            "training_events",
            batch,
            column_names=[
                "event_id", "event_ts", "user_id", "session_id",
                "event_type", "workout_id", "exercise_name",
                "duration_ms", "calories", "sets", "reps",
                "weight_kg", "rpe", "device", "metadata", "ip_country",
            ],
        )
        # Commit only after ClickHouse accepted the batch: this avoids losing
        # already-consumed Kafka records when the destination is unavailable.
        consumer.commit()
        print(f"[pipeline] Flushed {len(batch)} events (total={total})", flush=True)
        batch.clear()
        last_flush = time.monotonic()

    try:
        while True:
            records = consumer.poll(timeout_ms=1000)
            for messages in records.values():
                for message in messages:
                    batch.append(message.value)
                    total += 1

            # A poll timeout also wakes this loop so low-volume batches are
            # flushed on schedule even when no further Kafka messages arrive.
            if batch and (len(batch) >= BATCH_SIZE or (time.monotonic() - last_flush) >= FLUSH_INTERVAL):
                flush_batch()
    except KeyboardInterrupt:
        print("\n[pipeline] Stopped by user.", flush=True)
        try:
            flush_batch()
        except Exception as exc:
            print(f"[pipeline] Final flush failed type={type(exc).__name__}; details omitted.", flush=True)
            raise SystemExit(1) from None
    except Exception as exc:
        # Client-library exception text can contain connection details.
        print(f"[pipeline] Fatal error type={type(exc).__name__}; details omitted.", flush=True)
        raise SystemExit(1) from None
    finally:
        consumer.close()
        print(f"[pipeline] Done. Total processed: {total}", flush=True)


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
def main():
    import argparse
    parser = argparse.ArgumentParser(description="FitFlow Kafka → ClickHouse pipeline")
    parser.add_argument("--seed", type=int, default=0, help="Generate N synthetic events then run")
    args = parser.parse_args()

    ch = get_ch_client()
    # Verify connectivity
    ch.command("SELECT 1")
    print("[pipeline] ClickHouse OK")

    if args.seed > 0:
        seed_data(ch, args.seed)

    run_pipeline()


if __name__ == "__main__":
    main()
