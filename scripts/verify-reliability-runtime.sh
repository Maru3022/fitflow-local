#!/usr/bin/env bash
set -Eeuo pipefail

: "${E2E_JWT_TOKEN:?missing smoke JWT}"
: "${RUNNER_TEMP:?missing runner temporary directory}"

gateway_url=http://127.0.0.1:18075
compose=(docker compose -f compose.eureka-e2e.yaml)

outbox_table="$("${compose[@]}" exec -T postgres psql -X -U fitflow -d trains_db -Atqc "SELECT to_regclass('public.outbox_events')")"
test "$outbox_table" = "outbox_events"
flyway_version="$("${compose[@]}" exec -T postgres psql -X -U fitflow -d trains_db -Atqc "SELECT version FROM public.flyway_schema_history WHERE version = '1.0.1' AND success")"
test "$flyway_version" = "1.0.1"
echo "Trains Flyway migration 1.0.1 and outbox_events table are present"

gateway_status() {
  curl --silent --connect-timeout 2 --max-time 12 \
    --output /dev/null --write-out '%{http_code}' \
    -H "Authorization: Bearer $E2E_JWT_TOKEN" \
    "$gateway_url$1" || true
}

wait_gateway_status() {
  local path=$1
  local expected=$2
  for _ in $(seq 1 60); do
    status="$(gateway_status "$path")"
    if [ "$status" = "$expected" ]; then
      return 0
    fi
    sleep 2
  done
  echo "Gateway $path did not recover to $expected (last $status)" >&2
  return 1
}

"${compose[@]}" stop trains-service
sleep 3
for _ in $(seq 1 6); do
  status="$(gateway_status /api/v1/plans)"
  echo "Circuit fault probe status=$status"
done
test "$(gateway_status /api/v1/plans)" != "200"
"${compose[@]}" up -d --wait --wait-timeout 180 trains-service
wait_gateway_status /api/v1/plans 200
echo "Circuit breaker fallback and Trains-Service recovery completed"

kafka_outage_started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
"${compose[@]}" stop kafka
sleep 5
plan_during_kafka="$(curl --silent --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/reliability-plan-kafka.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -d "{\"name\":\"Kafka outage plan\",\"category\":\"Recovery\",\"durationMinutes\":30}" \
  "$gateway_url/api/v1/plans")"
test "$plan_during_kafka" = "201"
"${compose[@]}" start kafka
for _ in $(seq 1 60); do
  if "${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh \
    --bootstrap-server localhost:9092 --list >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
for _ in $(seq 1 60); do
  if "${compose[@]}" logs --since "$kafka_outage_started_at" --no-color trains-service 2>/dev/null |
    grep -E "Outbox event .* sent to topic" >/dev/null; then
    echo "Trains outbox recovered after Kafka outage"
    break
  fi
  sleep 2
done
"${compose[@]}" logs --since "$kafka_outage_started_at" --no-color trains-service 2>/dev/null |
  grep -E "Outbox event .* sent to topic" >/dev/null

"${compose[@]}" exec -T postgres psql -X -v ON_ERROR_STOP=1 -U fitflow -d trains_db \
  -c "SELECT to_regclass('public.train'), to_regclass('public.outbox_events');" \
  >/dev/null
"${compose[@]}" stop postgres
postgres_down_status="$(gateway_status /api/v1/plans)"
test "$postgres_down_status" != "200"
"${compose[@]}" start postgres
for _ in $(seq 1 60); do
  if "${compose[@]}" exec -T postgres pg_isready -U fitflow -d postgres >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
"${compose[@]}" exec -T postgres pg_isready -U fitflow -d postgres >/dev/null
"${compose[@]}" exec -T postgres psql -X -v ON_ERROR_STOP=1 -U fitflow -d trains_db \
  -c "SELECT to_regclass('public.train'), to_regclass('public.outbox_events');" \
  >/dev/null
wait_gateway_status /api/v1/plans 200
echo "PostgreSQL outage isolated and recovery preserved HTTP availability"

"${compose[@]}" stop redis
sleep 5
redis_down_status="$(gateway_status /api/v1/plans)"
test "$redis_down_status" != "200"
"${compose[@]}" start redis
for _ in $(seq 1 60); do
  if "${compose[@]}" exec -T redis redis-cli ping 2>/dev/null | grep -q PONG; then
    break
  fi
  sleep 2
done
wait_gateway_status /api/v1/plans 200
echo "Redis outage degraded safely and recovered"

"${compose[@]}" stop elasticsearch
sleep 5
post_down_status="$(curl --silent --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/reliability-post-es-down.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -d '{"authorDisplayName":"Reliability","text":"Elasticsearch outage","postType":"FREEFORM","visibility":"PUBLIC"}' \
  "$gateway_url/api/v1/posts")"
test "$post_down_status" != "201"
"${compose[@]}" start elasticsearch
for _ in $(seq 1 60); do
  if "${compose[@]}" exec -T elasticsearch curl -fsS \
    'http://localhost:9200/_cluster/health?wait_for_status=yellow&timeout=5s' >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
for _ in $(seq 1 60); do
  post_recovery_status="$(curl --silent --connect-timeout 3 --max-time 20 \
    -o "$RUNNER_TEMP/reliability-post-es-recovery.json" -w '%{http_code}' \
    -H 'Content-Type: application/json' \
    -H "Authorization: Bearer $E2E_JWT_TOKEN" \
    -d "{\"authorDisplayName\":\"Reliability\",\"text\":\"Elasticsearch recovery $(openssl rand -hex 4)\",\"postType\":\"FREEFORM\",\"visibility\":\"PUBLIC\"}" \
    "$gateway_url/api/v1/posts")"
  if [ "$post_recovery_status" = "201" ]; then
    break
  fi
  sleep 2
done
test "$post_recovery_status" = "201"
echo "Elasticsearch outage and re-indexing recovery completed"

"${compose[@]}" stop recommendation-service
"${compose[@]}" up -d --wait --wait-timeout 180 recommendation-service
for _ in $(seq 1 60); do
  status="$(gateway_status '/api/v1/feed/personalized?page=0&size=20')"
  if [ "$status" = "200" ]; then
    echo "Recommendation-Service restart recovered feed endpoint"
    break
  fi
  sleep 2
done
test "${status:-none}" = "200"

"${compose[@]}" stop training-service
"${compose[@]}" up -d --wait --wait-timeout 180 training-service
wait_gateway_status /api/v1/exercises 200
echo "Training-Service restart recovery completed"
