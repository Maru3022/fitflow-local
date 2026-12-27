# NGINX: local frontend and external HA ingress

## Local Docker Compose frontend

The frontend NGINX container is the local HTTP entry point. It serves the SPA,
exposes an exact `/healthz` endpoint, proxies `/api/` to API Gateway, applies
per-client request/connection limits, bounds upstream timeouts, and emits baseline
browser security headers. It is intentionally not an Internet-facing TLS endpoint.

Run isolated integration checks:

```bash
bash ./scripts/test-nginx.sh
```

The check validates NGINX syntax, exact health response, security headers, SPA
fallback, API proxying/forwarded headers and rate limiting.

## External production entry point

The Kubernetes HA overlay is in `k8s/ingress-ha/`. It uses the official F5
NGINX Ingress Controller OSS Helm chart (chart 2.9.2 / controller 5.8.2):
- Kubernetes Service type `LoadBalancer` for the external L4 load balancer.
- Three controller replicas minimum, autoscaling up to ten.
- PodDisruptionBudget with at least two available replicas.
- Pod spread across zones and strict anti-co-location across worker nodes.
- Readiness, rolling update, graceful termination and Prometheus metrics.

Render/lint the pinned chart and verify the HA resources:

```bash
bash ./scripts/test-ingress-ha.sh
```

Deploy according to `k8s/ingress-ha/README.md`. A cloud load-balancer integration
or MetalLB BGP deployment, public DNS, a valid TLS Secret, and at least three worker
nodes are required before external HA is operational. The repository does not hold
the user's cloud credentials, DNS zone, TLS private key, or cluster access, so CI
validates the rendered infrastructure rather than claiming that it has provisioned
a live public endpoint.

## Load-test scope

CI runs a bounded 1-to-50 VU k6 profile against the isolated NGINX health endpoint.
That measures the static NGINX path only. It does not prove API/Gateway capacity or
multi-zone failover. Production acceptance still needs an end-to-end load test and
a node/zone failure exercise against the provisioned cluster.
