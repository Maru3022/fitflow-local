#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=%s,line=%s::script command failed (exit %s)\\n" "${BASH_SOURCE[0]}" "$LINENO" "$status"; exit "$status"' ERR

: "${E2E_JWT_SECRET:?missing JWT secret}"
: "${E2E_INTERNAL_GATEWAY_SECRET:?missing internal gateway secret}"
: "${RUNNER_TEMP:?missing runner temporary directory}"

gateway_url=http://127.0.0.1:18075
compose=(docker compose -f compose.eureka-e2e.yaml)
suffix="$(openssl rand -hex 8)"
password="Block5-Security-${suffix}-Strong!"

register_user() {
  local prefix=$1
  local username="${prefix}_${suffix}"
  curl -sS --fail --connect-timeout 3 --max-time 20 \
    -H 'Content-Type: application/json' \
    -d "{\"username\":\"$username\",\"email\":\"$username@example.test\",\"fullName\":\"Block 5 Security\",\"password\":\"$password\"}" \
    "$gateway_url/api/v1/auth/register"
}

http_request() {
  local output=$1
  shift
  local status rc
  set +e
  status="$(curl -sS --connect-timeout 3 --max-time 20 \
    --output "$output" --write-out '%{http_code}' "$@" 2>>"$RUNNER_TEMP/security-curl-errors.log")"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ] || [[ ! "$status" =~ ^[0-9]{3}$ ]] || [ "$status" = "000" ]; then
    echo "INCONCLUSIVE: HTTP request failed before a valid status was received (curl=$rc status=$status)" >&2
    exit 1
  fi
  printf '%s' "$status"
}

probe_gateway_actuator() {
  local path=$1
  local body="$RUNNER_TEMP/security-actuator-$(printf '%s' "$path" | tr '/:' '__').body"
  local status
  status="$(http_request "$body" "$gateway_url$path")"
  case "$status" in
    401|403|404)
      echo "Gateway $path denied safely with HTTP $status"
      ;;
    200)
      echo "FAIL: Gateway publicly exposed $path with HTTP 200" >&2
      exit 1
      ;;
    500|502|503|504)
      echo "FAIL: Gateway $path returned HTTP $status instead of a security denial" >&2
      exit 1
      ;;
    *)
      echo "FAIL: Gateway $path returned unexpected HTTP $status" >&2
      exit 1
      ;;
  esac
}

probe_container_actuator() {
  local service=$1
  local port=$2
  local path=$3
  local response status
  set +e
  response="$("${compose[@]}" exec -T "$service" \
    sh -c "wget -S -O /tmp/fitflow-actuator-probe 'http://127.0.0.1:${port}${path}' 2>&1 || true")"
  set -e
  status="$(printf '%s\n' "$response" |
    sed -n 's/.*HTTP\/[0-9.]*[[:space:]]\([0-9][0-9][0-9]\).*/\1/p' |
    head -n 1)"
  if [[ ! "$status" =~ ^[0-9]{3}$ ]]; then
    echo "INCONCLUSIVE: $service$path returned no parseable HTTP status" >&2
    exit 1
  fi
  case "$status" in
    401|403|404)
      echo "$service $path denied safely with HTTP $status"
      ;;
    200)
      echo "FAIL: $service publicly exposed $path with HTTP 200" >&2
      exit 1
      ;;
    500|502|503|504)
      echo "FAIL: $service $path returned HTTP $status instead of a security denial" >&2
      exit 1
      ;;
    *)
      echo "FAIL: $service $path returned unexpected HTTP $status" >&2
      exit 1
      ;;
  esac
}

probe_container_gateway_trust() {
  local service=$1
  local port=$2
  local path=$3
  local response status
  response="$("${compose[@]}" exec -T "$service" sh -c "wget -S -O /dev/null --header='X-User-Id: block5-forged-user' --header='X-User-Role: ADMIN' 'http://127.0.0.1:${port}${path}' 2>&1 || true")"
  status="$(printf '%s\n' "$response" |
    sed -n 's/.*HTTP\/[0-9.]*[[:space:]]\([0-9][0-9][0-9]\).*/\1/p' |
    head -n 1)"
  if [ "$status" != "403" ]; then
    echo "FAIL: $service accepted spoofed Gateway identity headers or returned HTTP ${status:-none}" >&2
    exit 1
  fi
  echo "$service rejected spoofed Gateway identity headers with HTTP 403"
}

assert_controlled_error() {
  local file=$1
  if grep -Eqi 'stacktrace|stack trace|exception|password|authorization|jwt secret|internal.gateway.secret' "$file"; then
    echo "Error response leaked implementation or sensitive details: $file" >&2
    sed -E 's/(password|secret|token)=[^,; ]*/\1=<masked>/Ig' "$file" >&2
    exit 1
  fi
}

missing_status="$(http_request "$RUNNER_TEMP/security-missing.json" \
  "$gateway_url/api/v1/users/me")"
test "$missing_status" = "401"
echo "Missing bearer token is rejected with HTTP 401"

malformed_status="$(http_request "$RUNNER_TEMP/security-malformed-token.json" \
  -H 'Authorization: Bearer this.is.not.a.jwt' \
  "$gateway_url/api/v1/users/me")"
test "$malformed_status" = "401"
assert_controlled_error "$RUNNER_TEMP/security-malformed-token.json"
echo "Malformed bearer token is rejected with HTTP 401"

python3 - "$RUNNER_TEMP/security-expired.jwt" <<'PY'
import base64
import hashlib
import hmac
import json
import os
import sys
import time
import uuid

def encode(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=").decode()

header = encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
now = int(time.time())
claims = {
    "iss": "fitflow",
    "aud": ["fitflow-api"],
    "sub": str(uuid.uuid4()),
    "role": "ATHLETE",
    "type": "access",
    "iat": now - 120,
    "exp": now - 60,
}
payload = encode(json.dumps(claims, separators=(",", ":")).encode())
unsigned = f"{header}.{payload}"
signature = hmac.new(os.environ["E2E_JWT_SECRET"].encode(), unsigned.encode(), hashlib.sha256).digest()
with open(sys.argv[1], "w", encoding="ascii") as output:
    output.write(unsigned + "." + encode(signature))
PY
expired_token="$(cat "$RUNNER_TEMP/security-expired.jwt")"
expired_status="$(http_request "$RUNNER_TEMP/security-expired.json" \
  -H "Authorization: Bearer $expired_token" \
  "$gateway_url/api/v1/users/me")"
test "$expired_status" = "401"
echo "Expired bearer token is rejected with HTTP 401"

user_a="$(register_user block5_a)"
token_a="$(jq -er '.accessToken' <<<"$user_a")"
user_a_id="$(jq -er '.user.id' <<<"$user_a")"

# Change the first character of the signature segment. Changing only the
# final base64url character can alter unused padding bits without changing
# the decoded signature bytes, leaving the JWT valid.
signature_part="${token_a##*.}"
if [[ "${signature_part:0:1}" == "A" ]]; then
  tampered_signature="B${signature_part:1}"
else
  tampered_signature="A${signature_part:1}"
fi
tampered_token="${token_a%.*}.${tampered_signature}"
tampered_status="$(http_request "$RUNNER_TEMP/security-tampered.json" \
  -H "Authorization: Bearer $tampered_token" \
  "$gateway_url/api/v1/users/me")"
test "$tampered_status" = "401"
assert_controlled_error "$RUNNER_TEMP/security-tampered.json"
echo "Tampered bearer token is rejected with HTTP 401"

user_b="$(register_user block5_b)"
token_b="$(jq -er '.accessToken' <<<"$user_b")"
user_b_id="$(jq -er '.user.id' <<<"$user_b")"

self_status="$(http_request "$RUNNER_TEMP/security-self.json" \
  -H "Authorization: Bearer $token_a" \
  "$gateway_url/api/v1/users/me")"
test "$self_status" = "200"
echo "Authenticated profile access is available to the current principal"

bola_status="$(http_request "$RUNNER_TEMP/security-bola.json" \
  -H "Authorization: Bearer $token_a" \
  "$gateway_url/api/v1/users/$user_b_id")"
test "$bola_status" = "403"
echo "Cross-user profile access is denied with HTTP 403"

plan_create_status="$(http_request "$RUNNER_TEMP/security-plan-created.json" \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token_a" \
  -d '{"name":"Block 5 ownership probe","category":"Security","durationMinutes":25}' \
  "$gateway_url/api/v1/plans")"
test "$plan_create_status" = "201"
plan_id="$(jq -er '.id' "$RUNNER_TEMP/security-plan-created.json")"
plan_bola_status="$(http_request "$RUNNER_TEMP/security-plan-bola.json" \
  -H "Authorization: Bearer $token_b" \
  "$gateway_url/api/v1/plans/$plan_id")"
test "$plan_bola_status" = "404"
echo "Cross-user Trains-Service plan access is denied with HTTP 404"

role_status="$(http_request "$RUNNER_TEMP/security-role.json" \
  -H "Authorization: Bearer $token_a" \
  "$gateway_url/api/v1/users")"
test "$role_status" = "403"
echo "Non-admin user enumeration is denied with HTTP 403"

evil_origin_headers="$RUNNER_TEMP/security-cors-evil.headers"
set +e
evil_origin_status="$(curl -sS --dump-header "$evil_origin_headers" \
  --output "$RUNNER_TEMP/security-cors-evil.body" --write-out '%{http_code}' \
  --connect-timeout 3 --max-time 20 \
  -H 'Origin: https://evil.example' \
  -H 'Access-Control-Request-Method: GET' \
  -X OPTIONS \
  "$gateway_url/api/v1/users/me" 2>>"$RUNNER_TEMP/security-curl-errors.log")"
evil_origin_rc=$?
set -e
if [ "$evil_origin_rc" -ne 0 ] || [[ ! "$evil_origin_status" =~ ^[0-9]{3}$ ]] || [ "$evil_origin_status" = "000" ]; then
  echo "INCONCLUSIVE: untrusted CORS preflight did not produce a valid HTTP status" >&2
  exit 1
fi
if grep -qi '^access-control-allow-origin:' "$evil_origin_headers"; then
  echo "Gateway returned CORS headers for an untrusted origin" >&2
  exit 1
fi
case "$evil_origin_status" in
  200|400|403)
    ;;
  *)
    echo "FAIL: untrusted CORS preflight returned HTTP $evil_origin_status" >&2
    exit 1
    ;;
esac
echo "Untrusted CORS origin is not granted credentialed access"

set +e
allowed_status="$(curl -sS --dump-header "$RUNNER_TEMP/security-cors-allowed.headers" \
  --output "$RUNNER_TEMP/security-cors-allowed.body" --write-out '%{http_code}' \
  --connect-timeout 3 --max-time 20 \
  -H 'Origin: http://localhost:5173' \
  -H 'Access-Control-Request-Method: GET' \
  -X OPTIONS \
  "$gateway_url/api/v1/users/me" 2>>"$RUNNER_TEMP/security-curl-errors.log")"
allowed_origin_rc=$?
set -e
if [ "$allowed_origin_rc" -ne 0 ] || [[ ! "$allowed_status" =~ ^[0-9]{3}$ ]] || [ "$allowed_status" = "000" ]; then
  echo "INCONCLUSIVE: trusted CORS preflight did not produce a valid HTTP status" >&2
  exit 1
fi
grep -qi '^access-control-allow-origin: http://localhost:5173' "$RUNNER_TEMP/security-cors-allowed.headers"
grep -qi '^access-control-allow-credentials: true' "$RUNNER_TEMP/security-cors-allowed.headers"
test "$allowed_status" = "200"
echo "Configured frontend CORS origin is accepted"

malformed_payload_status="$(http_request "$RUNNER_TEMP/security-malformed-payload.json" \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $token_a" \
  -d '{"training_name":"","training_status":null}' \
  "$gateway_url/api/v1/trainings")"
test "$malformed_payload_status" = "400"
assert_controlled_error "$RUNNER_TEMP/security-malformed-payload.json"
echo "Malformed training payload is rejected with controlled HTTP 400"

gateway_actuator_status="$(http_request "$RUNNER_TEMP/security-gateway-env.txt" \
  "$gateway_url/actuator/env")"
echo "Gateway /actuator/env status: $gateway_actuator_status"
case "$gateway_actuator_status" in
  401|403|404)
    echo "Sensitive Gateway actuator environment endpoint is not publicly exposed"
    ;;
  200)
    echo "FAIL: Gateway publicly exposes /actuator/env with HTTP 200" >&2
    exit 1
    ;;
  *)
    echo "FAIL: Gateway /actuator/env returned unexpected HTTP $gateway_actuator_status" >&2
    exit 1
    ;;
esac

probe_gateway_actuator /actuator/heapdump
probe_gateway_actuator /actuator/configprops
probe_gateway_actuator /actuator/mappings
probe_gateway_actuator /actuator/beans
probe_gateway_actuator /actuator/conditions
# Eureka application IDs are uppercase; discovery-locator routes preserve that case.
probe_gateway_actuator /TRAINING-SERVICE/actuator/env
probe_gateway_actuator /TRAINS-SERVICE/actuator/env

training_container="$("${compose[@]}" ps -q training-service)"
test -n "$training_container"
probe_container_actuator training-service 8085 /actuator/env
probe_container_actuator training-service 8085 /actuator/heapdump
probe_container_actuator training-service 8085 /actuator/configprops
probe_container_actuator training-service 8085 /actuator/mappings
probe_container_actuator training-service 8085 /actuator/beans
probe_container_actuator training-service 8085 /actuator/conditions
trains_container="$("${compose[@]}" ps -q trains-service)"
test -n "$trains_container"
probe_container_actuator trains-service 8035 /actuator/env
probe_container_actuator trains-service 8035 /actuator/heapdump
probe_container_actuator trains-service 8035 /actuator/configprops
probe_container_actuator trains-service 8035 /actuator/mappings
probe_container_actuator trains-service 8035 /actuator/beans
probe_container_actuator trains-service 8035 /actuator/conditions

probe_container_gateway_trust training-service 8085 /api/v1/users
probe_container_gateway_trust trains-service 8035 /api/v1/plans

echo "Internal Actuator exposure checked through the isolated service network"

for secret_name in E2E_POSTGRES_PASSWORD E2E_JWT_SECRET E2E_INTERNAL_GATEWAY_SECRET; do
  secret_value="${!secret_name}"
  if docker compose -f compose.eureka-e2e.yaml logs --no-color 2>/dev/null |
      grep -F "$secret_value" >/dev/null; then
    echo "Sensitive value for $secret_name appeared in application logs" >&2
    exit 1
  fi
done
echo "Ephemeral secrets are absent from application logs"

test -n "$user_a_id"
test -n "$token_b"
