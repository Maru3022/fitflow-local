#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=%s,line=%s::Outbox DLT runtime check failed (exit %s)\n" "${BASH_SOURCE[0]}" "$LINENO" "$status"; exit "$status"' ERR

compose=(docker compose --project-name "${E2E_PROJECT_NAME:?missing isolated Compose project name}" -f compose.yaml -f compose.runtime-limits.yaml)
marker_prefix="fitflow-dlt-$(openssl rand -hex 6)"
original_topic="fitflow.dlt.e2e.original"

wait_for_dlt() {
  local database="$1"
  local table="$2"
  local key_column="$3"
  local key_value="$4"
  local label="$5"
  local status=""

  for _ in $(seq 1 90); do
    status="$("${compose[@]}" exec -T postgres psql -X -v ON_ERROR_STOP=1 -U fitflow -d "$database" -Atqc \
      "SELECT status FROM $table WHERE $key_column = '$key_value' ORDER BY created_at DESC LIMIT 1")"
    if [ "$status" = "DEAD_LETTER" ]; then
      echo "$label outbox row transitioned to DEAD_LETTER"
      return 0
    fi
    sleep 2
  done

  echo "$label outbox row did not reach DEAD_LETTER (last status: ${status:-missing})" >&2
  "${compose[@]}" exec -T postgres psql -X -U fitflow -d "$database" -c \
    "SELECT id, topic, status, retry_count, max_retries, next_attempt_at, error_message FROM $table WHERE $key_column = '$key_value'" >&2 || true
  return 1
}

verify_dlt_message() {
  local topic="$1"
  local marker="$2"
  local label="$3"
  local output

  output="$("${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-console-consumer.sh \
    --bootstrap-server localhost:9092 --topic "$topic" --from-beginning \
    --timeout-ms 15000 2>/dev/null || true)"
  if ! printf '%s\n' "$output" | grep -Fq "$marker"; then
    echo "$label DLT topic $topic did not contain the expected payload marker $marker" >&2
    return 1
  fi
  echo "$label DLT topic contains the dead-letter payload"
}

insert_outbox_row() {
  local database="$1"
  local table="$2"
  local marker="$3"
  local key="$4"
  local payload="{\"e2eMarker\":\"$marker\",\"test\":\"outbox-dlt-runtime\"}"
  local sql

  sql="INSERT INTO $table (topic, event_key, payload, status, retry_count, max_retries, next_attempt_at, created_at)
       VALUES ('$original_topic', '$key', '$payload', 'PENDING', 5, 5, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
       RETURNING id;"
  "${compose[@]}" exec -T postgres psql -X -v ON_ERROR_STOP=1 -U fitflow -d "$database" -Atqc "$sql"
}

echo "Waiting for all outbox-producing services to be running"
for service in training-service trains-service training-nutrition training-notification; do
  "${compose[@]}" up -d --wait --wait-timeout 180 "$service"
done

dlt_topics=(
  training.outbox.DLT
  trains.outbox.DLT
  nutrition.outbox.DLT
  training.notification.outbox.DLT
)
for topic in "${dlt_topics[@]}"; do
  "${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh \
    --bootstrap-server localhost:9092 --create --if-not-exists \
    --topic "$topic" --partitions 1 --replication-factor 1
done

# Training-Service Outbox
training_marker="${marker_prefix}-training"
training_key="$training_marker"
training_id="$(insert_outbox_row training_db outbox "$training_marker" "$training_key")"
test -n "$training_id"
wait_for_dlt training_db outbox event_key "$training_key" Training-Service
verify_dlt_message training.outbox.DLT "$training_marker" Training-Service

# Trains-Service has a separate UUID-keyed outbox_events table and its own poller.
trains_marker="${marker_prefix}-trains"
trains_id="$(cat /proc/sys/kernel/random/uuid)"
trains_payload="{\"e2eMarker\":\"$trains_marker\",\"test\":\"outbox-dlt-runtime\"}"
"${compose[@]}" exec -T postgres psql -X -v ON_ERROR_STOP=1 -U fitflow -d trains_db -Atqc \
  "INSERT INTO outbox_events (id, aggregate_type, aggregate_id, event_type, topic, \"key\", payload, status, retry_count, max_retries, created_at, next_attempt_at)
   VALUES ('$trains_id', 'FitFlowDltSmoke', '$trains_marker', 'DLT_SMOKE', '$original_topic', '$trains_marker', '$trains_payload', 'PENDING', 3, 3, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)"
wait_for_dlt trains_db outbox_events id "$trains_id" Trains-Service
verify_dlt_message trains.outbox.DLT "$trains_marker" Trains-Service

# Nutrition-Service Outbox
nutrition_marker="${marker_prefix}-nutrition"
nutrition_key="$nutrition_marker"
nutrition_id="$(insert_outbox_row nutrition_db outbox "$nutrition_marker" "$nutrition_key")"
test -n "$nutrition_id"
wait_for_dlt nutrition_db outbox event_key "$nutrition_key" Nutrition-Service
verify_dlt_message nutrition.outbox.DLT "$nutrition_marker" Nutrition-Service

# Notification-Service Outbox
notification_marker="${marker_prefix}-notification"
notification_key="$notification_marker"
notification_id="$(insert_outbox_row notification_db outbox "$notification_marker" "$notification_key")"
test -n "$notification_id"
wait_for_dlt notification_db outbox event_key "$notification_key" Notification-Service
verify_dlt_message training.notification.outbox.DLT "$notification_marker" Notification-Service

echo "All four service Outbox processors persisted DEAD_LETTER state and published their payloads to the configured Kafka DLT topics."
