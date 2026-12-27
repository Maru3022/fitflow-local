#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=%s,line=%s::script command failed (exit %s)\n" "${BASH_SOURCE[0]}" "$LINENO" "$status"; exit "$status"' ERR

: "${E2E_PROJECT_NAME:?missing isolated FitFlow project name}"
: "${OBSERVABILITY_PROJECT_NAME:?missing isolated observability project name}"
: "${E2E_JWT_TOKEN:?missing smoke JWT}"
: "${GRAFANA_ADMIN_USER:?missing Grafana smoke user}"
: "${GRAFANA_ADMIN_PASSWORD:?missing Grafana smoke password}"

export FITFLOW_NETWORK_NAME="${E2E_PROJECT_NAME}_default"
compose=(docker compose --project-name "$OBSERVABILITY_PROJECT_NAME" \
  -f integration/recommendation-service/docker-compose.observability.yml)
prometheus_url=http://127.0.0.1:9090
grafana_url=http://127.0.0.1:3000
loki_url=http://127.0.0.1:3100
jaeger_url=http://127.0.0.1:16686

wait_http() {
  local url=$1
  for _ in $(seq 1 90); do
    if curl --fail --silent --show-error --max-time 5 "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  echo "Timed out waiting for $url" >&2
  return 1
}

wait_target_up() {
  local job=$1
  for _ in $(seq 1 90); do
    if curl --fail --silent --show-error "$prometheus_url/api/v1/targets" |
      jq -e --arg job "$job" \
        '[.data.activeTargets[] | select(.labels.job == $job and .health == "up")] | length > 0' \
        >/dev/null; then
      echo "Prometheus target $job is UP"
      return 0
    fi
    sleep 2
  done
  echo "Prometheus target $job did not become UP" >&2
  return 1
}

prometheus_query() {
  curl --fail --silent --show-error --get "$prometheus_url/api/v1/query" \
    --data-urlencode "query=$1"
}

grafana_proxy_query() {
  local datasource=$1
  local endpoint=$2
  local query=$3
  local args=(
    --fail --silent --show-error
    --user "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD"
    --get "$grafana_url/api/datasources/proxy/uid/$datasource/$endpoint"
    --data-urlencode "query=$query"
  )
  if [ -n "${4:-}" ] && [ -n "${5:-}" ]; then
    args+=(--data-urlencode "start=$4" --data-urlencode "end=$5")
  fi
  curl "${args[@]}"
}

wait_for_trace_service() {
  local trace_id=$1
  local service=$2
  local trace_json="$RUNNER_TEMP/jaeger-trace-${service}.json"
  for _ in $(seq 1 60); do
    if curl --fail --silent --show-error \
      "$jaeger_url/api/traces/$trace_id" > "$trace_json" 2>/dev/null &&
      jq -e --arg trace "$trace_id" --arg service "$service" '
        [
          .data[]?
          | select((.traceID | ascii_downcase) == ($trace | ascii_downcase))
          | [.processes[]?.serviceName | ascii_downcase]
        ]
        | any(.[]; index($service) != null)
      ' "$trace_json" >/dev/null; then
      echo "Jaeger trace contains $service"
      return 0
    fi
    sleep 2
  done
  echo "Jaeger did not receive trace $trace_id from $service" >&2
  return 1
}

"${compose[@]}" up -d loki prometheus promtail grafana
wait_http "$prometheus_url/-/ready"
wait_http "$loki_url/ready"
wait_http "$grafana_url/api/health"
wait_http "$jaeger_url/"

for job in api-gateway training-service trains-service recommendation-service otel-collector prometheus; do
  wait_target_up "$job"
done

dashboard_promql='up{job=~"api-gateway|training-service|trains-service|recommendation-service"}'
if ! prometheus_query 'jvm_memory_used_bytes{area="heap",job="api-gateway"}' |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
  echo "Prometheus has no JVM heap samples from API Gateway" >&2
  exit 1
fi
if ! prometheus_query 'jvm_memory_used_bytes{area="heap",job=~"training-service|trains-service|recommendation-service"}' |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
  echo "Prometheus has no JVM heap samples from the backend application services" >&2
  exit 1
fi
if ! prometheus_query 'otelcol_process_uptime' |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
  echo "Prometheus has no OpenTelemetry Collector process metric" >&2
  exit 1
fi

trace_id="$(openssl rand -hex 16)"
training_parent="$(openssl rand -hex 8)"
trains_parent="$(openssl rand -hex 8)"
training_status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
  --connect-timeout 2 --max-time 20 \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -H "traceparent: 00-${trace_id}-${training_parent}-01" \
  http://127.0.0.1:18075/api/v1/exercises)"
if [ "$training_status" != "200" ]; then
  echo "Traced Gateway -> Training request returned HTTP $training_status" >&2
  exit 1
fi
trains_status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
  --connect-timeout 2 --max-time 20 \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -H "traceparent: 00-${trace_id}-${trains_parent}-01" \
  'http://127.0.0.1:18075/api/v1/calculator/1rm?weight=100&reps=5')"
if [ "$trains_status" != "200" ]; then
  echo "Traced Gateway -> Trains calculator request returned HTTP $trains_status" >&2
  exit 1
fi
training_error_parent="$(openssl rand -hex 8)"
training_error_status="$(curl --silent --output /dev/null --write-out '%{http_code}' \
  --connect-timeout 2 --max-time 20 \
  -H "Authorization: Bearer $E2E_JWT_TOKEN" \
  -H "traceparent: 00-${trace_id}-${training_error_parent}-01" \
  http://127.0.0.1:18075/api/v1/exercises/00000000-0000-0000-0000-000000000001)"
if [ "$training_error_status" != "404" ]; then
  echo "Controlled missing-exercise request returned HTTP $training_error_status, expected 404" >&2
  exit 1
fi
echo "Traced Gateway requests completed; trace_id=$trace_id"

if ! prometheus_query 'http_server_requests_seconds_count{job="api-gateway"}' |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
  echo "Prometheus has no live HTTP request metrics from API Gateway" >&2
  exit 1
fi
if ! prometheus_query 'http_server_requests_seconds_count{job=~"training-service|trains-service"}' |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
  echo "Prometheus has no live HTTP request metrics from the backend services" >&2
  exit 1
fi

wait_for_trace_service "$trace_id" api-gateway
wait_for_trace_service "$trace_id" training-service
wait_for_trace_service "$trace_id" trains-service

for datasource in prometheus loki; do
  health="$(curl --fail --silent --show-error --user \
    "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" \
    "$grafana_url/api/datasources/uid/$datasource/health")"
  printf '%s' "$health" | jq -e '.status == "OK"' >/dev/null
  echo "Grafana datasource $datasource is healthy"
done

dashboards="$(curl --fail --silent --show-error --user \
  "$GRAFANA_ADMIN_USER:$GRAFANA_ADMIN_PASSWORD" \
  "$grafana_url/api/search?type=dash-db")"
printf '%s' "$dashboards" |
  jq -e 'map(.title) | index("FitFlow Service Overview") != null and index("Recommendation Service Logs") != null' \
    >/dev/null
echo "Both provisioned Grafana dashboards are loaded"

grafana_metrics="$(grafana_proxy_query prometheus api/v1/query "$dashboard_promql")"
printf '%s' "$grafana_metrics" |
  jq -e '.status == "success" and (.data.result | length >= 4)' >/dev/null
echo "Grafana executed the dashboard Prometheus query with live service samples"

log_query="{job=~\"training-service|trains-service\"} |= \"$trace_id\""
log_start="$(date -u -d '10 minutes ago' +%s)000000000"
log_end="$(date -u +%s)000000000"
logs=''
for _ in $(seq 1 60); do
  logs="$(curl --fail --silent --show-error --get \
    "$loki_url/loki/api/v1/query_range" \
    --data-urlencode "query=$log_query" \
    --data-urlencode "start=$log_start" \
    --data-urlencode "end=$log_end" \
    --data-urlencode 'limit=100')"
  if printf '%s' "$logs" |
    jq -e --arg trace_id "$trace_id" \
      --argjson expected '["training-service","trains-service"]' '
      (.data.result | map(.stream.job) | unique) as $jobs
      | ($expected - $jobs | length) == 0
      and ([.data.result[].values[][1]] | any(contains($trace_id)))
    ' >/dev/null; then
    break
  fi
  sleep 2
done
printf '%s' "$logs" |
  jq -e --arg trace_id "$trace_id" \
      --argjson expected '["training-service","trains-service"]' '
    (.data.result | map(.stream.job) | unique) as $jobs
    | ($expected - $jobs | length) == 0
    and ([.data.result[].values[][1]] | any(contains($trace_id)))
  ' >/dev/null || {
    echo "Loki did not return trace-correlated logs from both backend services" >&2
    exit 1
  }
echo "Loki returned trace-correlated Training and Trains logs"
backend_trace_logs="$(printf '%s' "$logs" | jq -r \
  '[.data.result[] | select(.stream.job == "training-service" or .stream.job == "trains-service") | .values[][1]] | join("\n")')"
printf '%s' "$backend_trace_logs" |
  grep -Eiq "$trace_id[^[:xdigit:]]+[[:xdigit:]]{16}" || {
    echo "Trace-correlated backend logs lack a span ID" >&2
    exit 1
  }

grafana_logs="$(grafana_proxy_query loki loki/api/v1/query_range \
  "$log_query" "$log_start" "$log_end")"
printf '%s' "$grafana_logs" |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null
echo "Grafana executed the dashboard Loki query with trace-correlated log entries"

recommendation_logs=''
for _ in $(seq 1 60); do
  recommendation_logs="$(grafana_proxy_query loki loki/api/v1/query_range \
    '{job="recommendation-service"}' "$log_start" "$log_end")"
  if printf '%s' "$recommendation_logs" |
    jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null; then
    break
  fi
  sleep 2
done
printf '%s' "$recommendation_logs" |
  jq -e '.status == "success" and (.data.result | length > 0)' >/dev/null || {
    echo "Grafana Recommendation log dashboard query returned no application logs" >&2
    exit 1
  }
echo "Grafana Recommendation log dashboard query returned real application logs"
