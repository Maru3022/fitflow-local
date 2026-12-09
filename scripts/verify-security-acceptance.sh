#!/usr/bin/env bash
set -Eeuo pipefail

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
  curl -sS --connect-timeout 3 --max-time 20 \
    -o "$output" -w '%{http_code}' "$@"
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

def encode(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=").decode()

header = encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
claims = {
    "sub": "expired-security-probe",
    "role": "USER",
    "type": "access",
    "exp": int(time.time()) - 60,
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

role_status="$(http_request "$RUNNER_TEMP/security-role.json" \
  -H "Authorization: Bearer $token_a" \
  "$gateway_url/api/v1/users")"
test "$role_status" = "403"
echo "Non-admin user enumeration is denied with HTTP 403"

evil_origin_status="$(http_request "$RUNNER_TEMP/security-cors-evil.headers" \
  -H 'Origin: https://evil.example' \
  -H 'Access-Control-Request-Method: GET' \
  -X OPTIONS \
  "$gateway_url/api/v1/users/me")"
evil_origin_headers="$RUNNER_TEMP/security-cors-evil.headers"
curl -sS --dump-header "$evil_origin_headers" -o /dev/null --connect-timeout 3 --max-time 20 \
  -H 'Origin: https://evil.example' \
  -H 'Access-Control-Request-Method: GET' \
  -X OPTIONS \
  "$gateway_url/api/v1/users/me"
if grep -qi '^access-control-allow-origin:' "$evil_origin_headers"; then
  echo "Gateway returned CORS headers for an untrusted origin" >&2
  exit 1
fi
test "$evil_origin_status" = "403" || test "$evil_origin_status" = "400" || test "$evil_origin_status" = "200"
echo "Untrusted CORS origin is not granted credentialed access"

allowed_status="$(curl -sS --dump-header "$RUNNER_TEMP/security-cors-allowed.headers" \
  -o /dev/null --connect-timeout 3 --max-time 20 \
  -H 'Origin: http://localhost:5173' \
  -H 'Access-Control-Request-Method: GET' \
  -X OPTIONS \
  -w '%{http_code}' \
  "$gateway_url/api/v1/users/me")"
grep -qi '^access-control-allow-origin: http://localhost:5173' "$RUNNER_TEMP/security-cors-allowed.headers"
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

gateway_actuator_status="$(curl -sS --connect-timeout 3 --max-time 20 \
  -o "$RUNNER_TEMP/security-gateway-env.txt" -w '%{http_code}' \
  "$gateway_url/actuator/env")"
echo "Gateway /actuator/env status: $gateway_actuator_status"
if [ "$gateway_actuator_status" = "200" ]; then
  echo "Gateway publicly exposes /actuator/env with HTTP 200" >&2
  exit 1
fi
test "$gateway_actuator_status" = "404" ||
  test "$gateway_actuator_status" = "401" ||
  test "$gateway_actuator_status" = "403"
echo "Sensitive Gateway actuator environment endpoint is not publicly exposed"

training_container="$("${compose[@]}" ps -q training-service)"
test -n "$training_container"
if "${compose[@]}" exec -T training-service \
  sh -c 'wget -q -O /tmp/security-actuator-env http://localhost:8085/actuator/env' >/dev/null 2>&1; then
  "${compose[@]}" exec -T training-service \
    sh -c 'grep -Eqi "activeProfiles|propertySources|jwt|password|secret" /tmp/security-actuator-env' \
    >/dev/null 2>&1 && {
      echo "Training-Service exposes sensitive Actuator environment data internally" >&2
      exit 1
    }
fi
if "${compose[@]}" exec -T training-service \
  sh -c 'wget -q -O /tmp/security-actuator-healthdump http://localhost:8085/actuator/heapdump' >/dev/null 2>&1; then
  echo "Training-Service exposes the heapdump Actuator endpoint internally" >&2
  exit 1
fi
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
