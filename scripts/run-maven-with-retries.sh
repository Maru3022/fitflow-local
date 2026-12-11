#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <maven-image> <maven-arguments...>" >&2
  exit 2
fi

image="$1"
shift
attempts=3
runner_temp="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
cache_dir="$runner_temp/fitflow-maven-cache"
log_dir="$runner_temp/fitflow-maven-logs"
project_dir="$PWD"
project_name="$(basename "$project_dir")"
mkdir -p "$cache_dir" "$log_dir"

redacted_tail() {
  local count="$1"
  local file="$2"
  tail -n "$count" "$file" |
    sed -E \
      -e 's#(https?://[^:/[:space:]]+):[^@/[:space:]]+@#\1:[REDACTED]@#g' \
      -e 's/((password|token|secret|authorization|api[_-]?key|credential|private[_-]?key)[=:][[:space:]]*)[^[:space:],;]+/\1[REDACTED]/Ig'
}

for attempt in $(seq 1 "$attempts"); do
  log="$log_dir/${project_name}-attempt-${attempt}.log"
  echo "::group::Maven ${project_name} (attempt ${attempt}/${attempts})"
  if docker run --rm \
    --user "$(id -u):$(id -g)" \
    --env HOME=/tmp \
    --env MAVEN_CONFIG=/tmp/.m2 \
    --volume "$project_dir:/workspace" \
    --volume "$cache_dir:/tmp/m2" \
    --workdir /workspace \
    --entrypoint /bin/sh \
    "$image" \
    -c 'mvn -B -ntp -Dmaven.wagon.http.retryHandler.count=10 -Dmaven.repo.local=/tmp/m2 "$@"' \
    _ "$@" >"$log" 2>&1; then
    redacted_tail 80 "$log"
    echo "::endgroup::"
    exit 0
  else
    status=$?
  fi

  if [[ "$attempt" -lt "$attempts" ]] &&
    grep -Eqi 'Too Many Requests|status code: (429|5[0-9]{2})|Connection reset|Read timed out|Connect timed out|UnknownHostException|Temporary failure in name resolution|Could not resolve host|Remote host terminated the handshake|Network is unreachable' "$log"; then
    echo "::warning::Transient Maven repository/network error for ${project_name}; retrying."
    redacted_tail 40 "$log"
    echo "::endgroup::"
    sleep "$((attempt * 15))"
    continue
  fi

  echo "::error::Maven failed for ${project_name} (exit ${status}); retrying only transient repository/network errors is permitted."
  redacted_tail 200 "$log"
  echo "::endgroup::"
  exit "$status"
done

exit 1
