#!/usr/bin/env bash
set -euo pipefail

network="fitflow-nginx-test-$RANDOM"
nginx="fitflow-nginx-under-test-$RANDOM"
mock="fitflow-api-mock-$RANDOM"
site="$(mktemp -d)"
cleanup() {
  docker rm -f "$nginx" "$mock" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
  rm -rf "$site"
}
trap cleanup EXIT

mkdir -p "$site"
chmod 755 "$site"
printf '<!doctype html><html><body>fitflow-test-shell</body></html>\n' > "$site/index.html"
chmod 644 "$site/index.html"
docker network create "$network" >/dev/null

docker run -d --name "$mock" --network "$network" --network-alias api-gateway \
  python:3.12-alpine python -c '
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        body = (self.path + "|" + self.headers.get("X-Forwarded-Proto", "") + "|" + self.headers.get("X-Forwarded-Host", "")).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
HTTPServer(("0.0.0.0", 8075), H).serve_forever()
' >/dev/null

docker run --rm --network "$network" \
  -v "$PWD/frontend.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$site:/usr/share/nginx/html:ro" nginx:1.27-alpine nginx -t

docker run -d --name "$nginx" --network "$network" -p 127.0.0.1:18080:8080 \
  -v "$PWD/frontend.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$site:/usr/share/nginx/html:ro" nginx:1.27-alpine >/dev/null

if ! docker exec "$nginx" nginx -t; then
  docker logs "$nginx" || true
  exit 1
fi
for attempt in $(seq 1 30); do
  status="$(curl --silent --output /dev/null --write-out '%{http_code}' http://127.0.0.1:18080/healthz || true)"
  if [[ "$status" == "200" ]]; then break; fi
  sleep 1
done
if [[ "$status" != "200" ]]; then
  echo "Expected /healthz=200, got $status" >&2
  docker logs "$nginx" >&2 || true
  exit 1
fi

health="$(curl --silent --show-error -i http://127.0.0.1:18080/healthz)"
grep -q 'HTTP/1.1 200' <<<"$health"
grep -q 'X-Content-Type-Options: nosniff' <<<"$health"
grep -q 'X-Frame-Options: SAMEORIGIN' <<<"$health"
grep -q 'Referrer-Policy: strict-origin-when-cross-origin' <<<"$health"
grep -q 'Permissions-Policy:' <<<"$health"
grep -q 'ok' <<<"$health"

spa="$(curl --silent --show-error --fail http://127.0.0.1:18080/a/client/route)"
grep -q 'fitflow-test-shell' <<<"$spa"

api="$(curl --silent --show-error --fail http://127.0.0.1:18080/api/probe)"
grep -q '/api/probe|http|127.0.0.1:18080' <<<"$api"

statuses="$(seq 1 100 | xargs -P 40 -I{} sh -c 'curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:18080/api/rate-probe' | sort | uniq -c)"
grep -q '429' <<<"$statuses"

echo "Nginx validation passed: syntax, exact health endpoint, SPA fallback, API proxy/forwarded headers, security headers, and rate limiting."
