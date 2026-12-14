# Nginx validation

The frontend container is the HTTP entry point for the local Compose stack. Its Nginx
configuration provides SPA fallback, an exact /healthz endpoint, API proxying to the
Gateway, request/connection limits, bounded proxy timeouts, and baseline browser
security headers.

TLS is intentionally not terminated in this container: the Compose service is an
internal/local HTTP endpoint. A public deployment must terminate TLS at its ingress,
load balancer, or reverse proxy and must pass the original forwarded scheme/host
through a trusted proxy boundary. Do not expose this container directly to the
internet without that TLS layer.

Run the isolated integration checks with:

```bash
bash ./scripts/test-nginx.sh
```

The CI workflow runs the syntax/integration checks and a bounded 10-to-50 VU k6
test against /healthz. This measures Nginx's static health path only; it is not a
claim that downstream API services sustain the same concurrency. End-to-end API
capacity must be measured against the deployed Gateway and service dependencies.
