#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=%s,line=%s::script command failed (exit %s)\\n" "${BASH_SOURCE[0]}" "$LINENO" "$status"; exit "$status"' ERR

: "${E2E_JWT_TOKEN:?missing smoke JWT}"
: "${E2E_INTERNAL_GATEWAY_SECRET:?missing internal gateway secret}"
: "${RUNNER_TEMP:?missing runner temporary directory}"

gateway_url=http://127.0.0.1:18075
management_url=http://127.0.0.1:18081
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

kafka_outage_started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
"${compose[@]}" stop kafka
sleep 5
plan_payload="$(jq -nc '{name:"Kafka outage plan",category:"Recovery",durationMinutes:30}')"
plan_during_kafka="$(curl --silent --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/reliability-plan-kafka.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -d "$plan_payload" \
  "$gateway_url/api/v1/plans")"
test "$plan_during_kafka" = "201"
kafka_outage_plan_id="$(jq -er '.id | tostring | select(test("^[0-9]+$"))' "$RUNNER_TEMP/reliability-plan-kafka.json")"
"${compose[@]}" start kafka
for _ in $(seq 1 60); do
  if "${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh \
    --bootstrap-server localhost:9092 --list >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
"${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-topics.sh \
  --bootstrap-server localhost:9092 --list >/dev/null
outbox_status=UNKNOWN
for _ in $(seq 1 60); do
  outbox_status="$("${compose[@]}" exec -T postgres psql -X -U fitflow -d trains_db -Atqc \
    "SELECT status FROM outbox_events WHERE aggregate_id = '$kafka_outage_plan_id' AND topic = 'train-events' ORDER BY created_at DESC LIMIT 1")"
  if [ "$outbox_status" = "SENT" ]; then
    break
  fi
  sleep 2
done
test "$outbox_status" = "SENT" || {
  echo "Outbox event for plan $kafka_outage_plan_id did not reach SENT after Kafka recovery (status: $outbox_status)" >&2
  "${compose[@]}" exec -T postgres psql -X -U fitflow -d trains_db -c \
    "SELECT id, aggregate_id, topic, status, retry_count, error_message FROM outbox_events WHERE aggregate_id = '$kafka_outage_plan_id'" >&2
  exit 1
}
kafka_messages="$("${compose[@]}" exec -T kafka /opt/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server localhost:9092 --topic train-events --from-beginning --timeout-ms 10000 2>/dev/null || true)"
printf '%s\n' "$kafka_messages" | jq -e --arg id "$kafka_outage_plan_id" 'select(.trainId == $id)' >/dev/null
echo "Trains outbox event for plan $kafka_outage_plan_id was persisted during outage and observed in Kafka after recovery"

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
# Evidence closure: assert state transitions and persisted business data.
# All resources remain isolated to this ephemeral Compose project.

wait_for_management_prometheus() {
  local status=
  for _ in $(seq 1 30); do
    status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
      --connect-timeout 2 --max-time 5 "$management_url/actuator/prometheus" || true)"
    if [ "$status" = "200" ]; then
      echo "Gateway management Prometheus endpoint is reachable on port 8081"
      return 0
    fi
    sleep 1
  done
  echo "Gateway management Prometheus endpoint did not return HTTP 200 on port 8081 (last status: ${status:-no response})" >&2
  return 1
}

circuit_state_value() {
  local state=$1
  local metrics
  # MANAGEMENT_SERVER_PORT is isolated on 8081; it is deliberately separate
  # from the public Gateway application port 8075.
  metrics="$(curl --fail --silent --show-error --connect-timeout 2 --max-time 5 \
    "$management_url/actuator/prometheus")" || return 1
  # Aggregate every matching series: an active state is represented by a gauge of 1.
  printf '%s\n' "$metrics" |
    awk -v name="trainsCircuitBreaker" -v state="$state" '
      $1 ~ /^resilience4j_circuitbreaker_state\{/ &&
      index($1, "name=\"" name "\"") &&
      index($1, "state=\"" state "\"") {
        value = $NF + 0
        if (!found || value > maximum) maximum = value
        found = 1
      }
      END {
        if (found) print maximum
        else print 0
      }
    '
}

wait_for_circuit_state() {
  local expected=$1
  local value=0
  for _ in $(seq 1 45); do
    value="$(circuit_state_value "$expected" 2>/dev/null || echo 0)"
    if jq -en --argjson value "$value" '$value >= 1' >/dev/null; then
      echo "trainsCircuitBreaker entered $expected"
      return 0
    fi
    sleep 1
  done
  echo "trainsCircuitBreaker did not enter $expected (last metric value: $value)" >&2
  return 1
}

wait_for_trains_registration() {
  local registration_started_at_ms=$1
  local container_id hostname registry_json current_instance instance_status instance_dirty_timestamp
  container_id="$(docker compose -f compose.eureka-e2e.yaml ps -q trains-service)"
  test -n "$container_id"
  hostname="$(docker inspect --format '{{.Config.Hostname}}' "$container_id")"

  # A stopped/restarted Compose container keeps the same hostname and Eureka
  # instanceId. Require a fresh lastDirtyTimestamp so a stale lease from the
  # previous process cannot satisfy the recovery assertion. Query the full
  # registry endpoint consumed by EurekaDiscoveryClient, not the per-app view.
  for attempt in $(seq 1 90); do
    registry_json="$(curl --fail --silent --show-error -H 'Accept: application/json' \
      http://127.0.0.1:18761/eureka/apps || true)"
    current_instance="$(jq -c --arg hostname "$hostname" --argjson started "$registration_started_at_ms" '
      [
        (.applications.application // [] | if type == "array" then .[] else . end)
        | select((.name // "") == "TRAINS-SERVICE")
        | (.instance // [] | if type == "array" then .[] else . end)
        | select((.instanceId // "") | startswith($hostname))
        | select(((.lastDirtyTimestamp // 0) | tonumber) > $started)
      ]
      | sort_by(.lastDirtyTimestamp)
      | if length == 0 then empty else last end
    ' <<<"$registry_json" 2>/dev/null || true)"
    # Bash's ${value:-{}} expansion appends an extra closing brace to a
    # non-empty value (for example, valid JSON becomes invalid JSON). Keep the
    # empty-object fallback explicit so jq receives exactly one JSON document.
    if [ -z "$current_instance" ]; then
      current_instance='{}'
    fi
    instance_status="$(jq -r '.status // "MISSING"' <<<"$current_instance")"
    instance_dirty_timestamp="$(jq -r '.lastDirtyTimestamp // "n/a"' <<<"$current_instance")"

    if [ "$instance_status" = "UP" ]; then
      echo "Fresh Trains-Service instance $hostname registered UP in Eureka (lastDirtyTimestamp=$instance_dirty_timestamp)"
      return 0
    fi

    if (( attempt % 10 == 0 )); then
      echo "Waiting for fresh Trains-Service registration (status: $instance_status, lastDirtyTimestamp: $instance_dirty_timestamp)"
    fi
    sleep 2
  done

  echo "Fresh Trains-Service instance $hostname did not become UP in Eureka (last status: $instance_status, lastDirtyTimestamp: $instance_dirty_timestamp)" >&2
  echo "Current Trains-Service registry entry:" >&2
  jq --arg hostname "$hostname" '
    [
      (.applications.application // [] | if type == "array" then .[] else . end)
      | select((.name // "") == "TRAINS-SERVICE")
      | (.instance // [] | if type == "array" then .[] else . end)
      | select((.instanceId // "") | startswith($hostname))
    ]
  ' <<<"$registry_json" >&2 || true
  echo "Trains-Service actuator health at failure:" >&2
  docker compose -f compose.eureka-e2e.yaml exec -T trains-service \
    wget -q -O - http://127.0.0.1:8035/actuator/health >&2 || true
  echo "Trains-Service readiness health at failure:" >&2
  docker compose -f compose.eureka-e2e.yaml exec -T trains-service \
    wget -q -O - http://127.0.0.1:8035/actuator/health/readiness >&2 || true
  echo "Trains-Service container health:" >&2
  docker inspect --format '{{json .State.Health}}' "$container_id" >&2 || true
  return 1
}
echo "Verifying explicit CircuitBreaker state transitions"
wait_for_management_prometheus
docker compose -f compose.eureka-e2e.yaml stop trains-service
for attempt in $(seq 1 10); do
  status="$(gateway_status /api/v1/plans)"
  echo "Circuit state probe $attempt returned HTTP $status"
  sleep 0.3
done
wait_for_circuit_state open
trains_restart_started_at_ms="$(date +%s%3N)"
docker compose -f compose.eureka-e2e.yaml up -d --wait --wait-timeout 180 trains-service
wait_for_trains_registration "$trains_restart_started_at_ms"
# Eureka's health handler can initially publish DOWN while the application
# starts. The Gateway's Eureka client refreshes the full registry every 5s and
# its LoadBalancer cache is disabled, but recovery is still asynchronous.
# Probe only while the breaker is HALF_OPEN (or CLOSED), allowing bounded
# retries across complete OPEN -> HALF_OPEN cycles instead of assuming that
# Eureka UP means the Gateway has already consumed the new registry snapshot.
recovery_succeeded=false
saw_half_open=false
for attempt in $(seq 1 90); do
  half_open_value="$(circuit_state_value half_open 2>/dev/null || echo 0)"
  closed_value="$(circuit_state_value closed 2>/dev/null || echo 0)"
  open_value="$(circuit_state_value open 2>/dev/null || echo 0)"

  if jq -en --argjson value "$half_open_value" '$value >= 1' >/dev/null; then
    saw_half_open=true
    status="$(gateway_status /api/v1/plans)"
    echo "Circuit recovery probe $attempt in HALF_OPEN returned HTTP $status"
  elif jq -en --argjson value "$closed_value" '$value >= 1' >/dev/null; then
    status="$(gateway_status /api/v1/plans)"
    echo "Circuit recovery probe $attempt in CLOSED returned HTTP $status"
    if [ "$status" = "200" ]; then
      recovery_succeeded=true
      break
    fi
  elif jq -en --argjson value "$open_value" '$value >= 1' >/dev/null; then
    if (( attempt % 10 == 0 )); then
      echo "Circuit remains OPEN while waiting for the next bounded recovery probe"
    fi
  else
    echo "Circuit state metrics are not yet reporting a stable state (attempt $attempt)"
  fi

  sleep 1
done

test "$saw_half_open" = true || {
  echo "CircuitBreaker never entered HALF_OPEN after Trains-Service re-registration" >&2
  exit 1
}
test "$recovery_succeeded" = true || {
  echo "Gateway did not recover Trains-Service routing to HTTP 200 within 90 recovery checks" >&2
  exit 1
}
wait_for_circuit_state closed
for attempt in 1 2 3; do
  status="$(gateway_status /api/v1/plans)"
  test "$status" = "200" || {
    echo "Gateway returned HTTP $status after CircuitBreaker recovery (probe $attempt)" >&2
    exit 1
  }
done
echo "CircuitBreaker state transition OPEN -> HALF_OPEN -> CLOSED verified with stable Gateway routing"

echo "Verifying PostgreSQL business-row persistence across restart"
plan_status="$(curl --silent --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/reliability-plan-persistence.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -d '{"name":"PostgreSQL persistence probe","category":"Recovery","durationMinutes":37}' \
  http://127.0.0.1:18075/api/v1/plans)"
test "$plan_status" = "201"
plan_id="$(jq -er '.id | tostring | select(test("^[0-9]+$"))' "$RUNNER_TEMP/reliability-plan-persistence.json")"
docker compose -f compose.eureka-e2e.yaml stop postgres
sleep 3
docker compose -f compose.eureka-e2e.yaml start postgres
for _ in $(seq 1 60); do
  if docker compose -f compose.eureka-e2e.yaml exec -T postgres pg_isready -U fitflow -d postgres >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker compose -f compose.eureka-e2e.yaml exec -T postgres pg_isready -U fitflow -d postgres >/dev/null
wait_gateway_status /api/v1/plans 200
curl --fail --silent --show-error --connect-timeout 3 --max-time 20 \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  "http://127.0.0.1:18075/api/v1/plans/$plan_id" \
  -o "$RUNNER_TEMP/reliability-plan-persistence-after.json"
jq -e --arg id "$plan_id" '
  (.id | tostring) == $id
  and .name == "PostgreSQL persistence probe"
  and .category == "Recovery"
  and .durationMinutes == 37
' "$RUNNER_TEMP/reliability-plan-persistence-after.json" >/dev/null
db_plan_count="$(docker compose -f compose.eureka-e2e.yaml exec -T postgres \
  psql -X -U fitflow -d trains_db -Atqc \
  "SELECT count(*) FROM train WHERE id = $plan_id AND name = 'PostgreSQL persistence probe' AND category = 'Recovery' AND duration_minutes = 37")"
test "$db_plan_count" = "1"
echo "PostgreSQL restart preserved business row $plan_id through API and SQL verification"

echo "Verifying Redis feed-cache fallback independently of Gateway rate limiting"
redis_test_user="reliability-redis-$(openssl rand -hex 6)"
feed_before_file="$RUNNER_TEMP/reliability-feed-before-redis-outage.json"
feed_status=000
fetch_recommendation_feed() {
  local output_file="$1"
  local max_time="$2"
  local response
  if response="$(docker compose -f compose.eureka-e2e.yaml exec -T recommendation-service \
    curl --silent --show-error --connect-timeout 2 --max-time "$max_time" \
    --output - --write-out $'\n%{http_code}' \
    -H "X-User-Id: $redis_test_user" \
    -H "X-Internal-Gateway-Secret: $E2E_INTERNAL_GATEWAY_SECRET" \
    'http://127.0.0.1:8026/api/v1/feed/personalized?page=0&size=20')"; then
    feed_status="${response##*$'\n'}"
    case "$feed_status" in
      [0-9][0-9][0-9]) ;;
      *) feed_status=000; return 1 ;;
    esac
    if ! printf '%s' "${response%$'\n'*}" > "$output_file"; then
      feed_status=000
      return 1
    fi
    return 0
  fi
  feed_status=000
  return 1
}
# Use a fresh user ID so this request cannot pass by reading a pre-existing feed cache.
# This also proves PostgreSQL/Elasticsearch-backed feed computation is healthy after
# the preceding PostgreSQL restart before Redis is taken down.
for attempt in $(seq 1 12); do
  if fetch_recommendation_feed "$feed_before_file" 8 \
      && [ "$feed_status" = "200" ] \
      && jq -e '.posts | type == "array"' "$feed_before_file" >/dev/null; then
    break
  fi
  sleep 2
done
test "$feed_status" = "200" && jq -e '.posts | type == "array"' "$feed_before_file" >/dev/null || {
  echo "Recommendation feed did not prove a fresh DB/Elasticsearch-backed response before Redis outage (HTTP $feed_status)" >&2
  docker compose -f compose.eureka-e2e.yaml logs --since 3m --no-color recommendation-service | tail -n 80 >&2
  exit 1
}
echo "Recommendation feed computed successfully with Redis available after PostgreSQL restart"

redis_outage_started_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
docker compose -f compose.eureka-e2e.yaml stop redis
sleep 3
feed_after_file="$RUNNER_TEMP/reliability-feed-during-redis-outage.json"
feed_degraded_status=000
if fetch_recommendation_feed "$feed_after_file" 20; then
  feed_degraded_status="$feed_status"
fi
test "$feed_degraded_status" = "200" && jq -e '.posts | type == "array"' "$feed_after_file" >/dev/null || {
  echo "Feed endpoint failed its Redis outage fallback (HTTP $feed_degraded_status)" >&2
  docker compose -f compose.eureka-e2e.yaml logs --since "$redis_outage_started_at" --no-color recommendation-service | tail -n 100 >&2
  exit 1
}
docker compose -f compose.eureka-e2e.yaml start redis
for _ in $(seq 1 60); do
  if docker compose -f compose.eureka-e2e.yaml exec -T redis redis-cli ping 2>/dev/null | grep -q PONG; then
    break
  fi
  sleep 2
done
docker compose -f compose.eureka-e2e.yaml exec -T redis redis-cli ping 2>/dev/null | grep -q PONG
feed_after_recovery_file="$RUNNER_TEMP/reliability-feed-after-redis-recovery.json"
feed_recovered_status=000
if fetch_recommendation_feed "$feed_after_recovery_file" 20; then
  feed_recovered_status="$feed_status"
fi
test "$feed_recovered_status" = "200" || {
  echo "Feed endpoint failed after Redis recovery (HTTP $feed_recovered_status)" >&2
  docker compose -f compose.eureka-e2e.yaml logs --since "$redis_outage_started_at" --no-color recommendation-service | tail -n 100 >&2
  exit 1
}
jq -e '.posts | type == "array"' "$feed_after_recovery_file" >/dev/null
wait_gateway_status /api/v1/plans 200
echo "Recommendation feed remained available during Redis outage and after Redis recovery"

echo "Verifying Elasticsearch document persistence and retrieval across restart"
post_text="Elasticsearch persistence probe $(openssl rand -hex 4)"
post_status="$(curl --silent --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/reliability-es-persistence.json" -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -d "{\"authorDisplayName\":\"Reliability\",\"text\":\"$post_text\",\"postType\":\"FREEFORM\",\"visibility\":\"PUBLIC\"}" \
  http://127.0.0.1:18075/api/v1/posts)"
test "$post_status" = "201"
post_id="$(jq -er '.id' "$RUNNER_TEMP/reliability-es-persistence.json")"
docker compose -f compose.eureka-e2e.yaml stop elasticsearch
sleep 3
docker compose -f compose.eureka-e2e.yaml start elasticsearch
for _ in $(seq 1 60); do
  if docker compose -f compose.eureka-e2e.yaml exec -T elasticsearch curl -fsS \
    'http://localhost:9200/_cluster/health?wait_for_status=yellow&timeout=5s' >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker compose -f compose.eureka-e2e.yaml exec -T elasticsearch curl -fsS \
  'http://localhost:9200/_cluster/health?wait_for_status=yellow&timeout=5s' >/dev/null
curl --fail --silent --show-error --retry 30 --retry-connrefused --retry-delay 2 \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  "http://127.0.0.1:18075/api/v1/posts/$post_id" \
  -o "$RUNNER_TEMP/reliability-es-persistence-after.json"
jq -e --arg id "$post_id" --arg text "$post_text" \
  '.id == $id and .text == $text' \
  "$RUNNER_TEMP/reliability-es-persistence-after.json" >/dev/null
echo "Elasticsearch retained and served the same document after restart"

echo "Verifying Kafka pending-event replay after Recommendation-Service restart"
docker compose -f compose.eureka-e2e.yaml stop recommendation-service
consumer_event_id="reliability-consumer-replay-$(openssl rand -hex 6)"
consumer_event_text="Kafka event replay after Recommendation-Service restart"
consumer_event="$(jq -nc --arg id "$consumer_event_id" --arg text "$consumer_event_text" \
  '{postId:$id,authorId:"reliability-user",text:$text,tags:["reliability"],category:"Recovery",postType:"FREEFORM",createdAt:(now|todate)}')"
printf '%s\n' "$consumer_event" | docker compose -f compose.eureka-e2e.yaml exec -T kafka \
  /opt/kafka/bin/kafka-console-producer.sh --bootstrap-server localhost:9092 --topic post-created
docker compose -f compose.eureka-e2e.yaml up -d --wait --wait-timeout 180 recommendation-service
consumer_doc_found=false
for _ in $(seq 1 60); do
  if docker compose -f compose.eureka-e2e.yaml exec -T elasticsearch curl --fail --silent \
    "http://localhost:9200/posts/_doc/$consumer_event_id" |
    jq -e --arg id "$consumer_event_id" --arg text "$consumer_event_text" \
      '.found == true and ._source.id == $id and ._source.text == $text' >/dev/null; then
    consumer_doc_found=true
    break
  fi
  sleep 2
done
test "$consumer_doc_found" = "true"
echo "Kafka consumer replayed a pending event after Recommendation-Service restart"
