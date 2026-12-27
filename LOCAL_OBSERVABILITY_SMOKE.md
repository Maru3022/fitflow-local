# Local runtime and observability smoke plan

This is a staged, manual smoke plan. It does not start the full Compose project.
Run it only after checking available memory, disk space, and the ownership of
currently running Docker containers. Check current available RAM and disk space before starting. Do not run the full stack automatically.

The optional metrics/logging overlay is maintained in the Recommendation-Service checkout at
`docker-compose.observability.yml`. It joins the `fitflow-local_default` Docker
network created by this Compose project. Configure its required Grafana
credentials as described in that checkout's observability guide before starting
the overlay.

Before attempting startup, verify that this worktree has the sibling source
directories referenced by `compose.yaml` build contexts (for example
`../API_Gateway` and `../Training-Servive`) and the shared Dockerfile path. The
current `D:\FitFlowWorktrees` layout does not contain those exact sibling paths,
so image builds from this worktree are presently blocked. Do not copy or move
other worktrees to work around this; use an existing checkout layout that
resolves these paths or fix build-context portability in a separately scoped
change.

## Staged startup and checks

Run commands from this repository root in PowerShell. First confirm that the
named services are not already running; do not restart or stop any pre-existing
containers. Each `up` command names only the requested services; Compose may
also start their declared dependencies. Do not run `start.ps1` for this smoke
plan because it starts the full application.

| Stage | Services and dependencies | Readiness check and expected result | Data affected |
|---|---|---|---|
| 1. Infrastructure | Run `docker compose up -d postgres redis kafka elasticsearch`. | `docker compose ps` reports each service `healthy`. PostgreSQL uses `pg_isready`, Redis uses `PING`, Kafka lists topics, and Elasticsearch waits for yellow cluster health. | PostgreSQL uses `fitflow-local_postgres-data`; Elasticsearch uses `fitflow-local_elastic-data`. Redis and Kafka have no named data volume in this Compose file; their local state is not persistent across container recreation. |
| 2. Eureka | Run `docker compose up -d eureka-server`. | Container health check passes at `/actuator/health/liveness`; the Eureka registry is available inside the Compose network on port 8761. | No dedicated volume. |
| 3. Tracing backend | Run `docker compose up -d jaeger otel-collector`; Collector depends on Jaeger. Start these before Gateway because Gateway declares the Collector as a dependency. | Jaeger UI responds at `http://127.0.0.1:16686`; Collector health responds at `http://127.0.0.1:13133`. OTLP receivers are published only on loopback at 4317/4318. | No volume is defined for Jaeger, so trace storage is ephemeral. Collector is stateless. |
| 4. Gateway | Run `docker compose up -d api-gateway`; it depends on healthy Redis and Eureka and a started Collector. | `Invoke-RestMethod http://127.0.0.1:8075/actuator/health/readiness` returns `status: UP`; Gateway health is also represented in Docker health status. | No dedicated volume. |
| 5. Business services | Run `docker compose up -d training-service trains-service`; each depends on PostgreSQL, Redis, Kafka, and Eureka. | Docker health checks call `/actuator/health/liveness`; check `docker compose ps` for `healthy`. Verify Eureka registrations and make a harmless service request through Gateway before exercising write APIs. | Their PostgreSQL schemas use `fitflow-local_postgres-data`; no new database or volume is created. |
| 6. Metrics and logs | In the Recommendation-Service checkout, run `docker compose -f docker-compose.observability.yml --env-file .env up -d loki prometheus promtail grafana`. Dependencies include the FitFlow network, local Docker API for Promtail log discovery, and the Grafana password from the untracked `.env`. | Prometheus targets should be `UP` for the configured Java services and Collector. Grafana should show provisioned Prometheus/Loki datasources and dashboards; query Loki for `{job="training-service"}` after generating a request. Loki is not published to the host. Grafana and Prometheus are loopback-only. | Recommendation observability uses its own named volumes for Loki data, Prometheus TSDB, Grafana state, and Promtail positions. It does not mount FitFlow PostgreSQL or Elasticsearch volumes. |

Use the existing Compose health checks for container readiness; do not treat a
running container as ready. After Eureka registration, check its registry from
inside the Compose network. Then try the Gateway discovery routes
`/training-service/actuator/health/readiness` and
`/trains-service/actuator/health/readiness`; expect HTTP 200 and `status: UP`.
If the service security configuration rejects actuator routes through Gateway,
use a harmless authenticated read-only business route instead. The existing
`smoke-test.ps1` exercises additional services and writes synthetic application
records, so it is not part of this minimal smoke plan.

The current main Compose file includes the patched local Jaeger and custom OpenTelemetry Collector. Gateway and Saga send traces to OTLP; Recommendation tracing configuration depends on the pinned service checkout.
Training-Service has an OpenTelemetry bridge plus a Zipkin exporter dependency,
but the local Collector config exposes only OTLP receivers and the Compose file
does not configure a Training trace-export endpoint. Therefore this plan only
prepares metrics/log checks for Training and Trains; do not expect or claim a
trace crossing those services until their exporter and receiver are aligned.

## Safe stop

Stop only the services started by this plan, leaving containers and volumes in
place:

```powershell
docker compose stop api-gateway training-service trains-service eureka-server otel-collector jaeger postgres redis kafka elasticsearch
Push-Location 'D:\FitFlowWorktrees\Recommendation-observability-hardening'
docker compose -f docker-compose.observability.yml stop grafana promtail prometheus loki
Pop-Location
```

Replace the placeholder with the active Recommendation-Service checkout path.
`.\stop.ps1` also uses `docker compose stop` but stops all services in this
Compose project; use it only if no unrelated FitFlow containers are running.
Do not use `docker compose down -v`, remove named volumes, or run cleanup
commands as part of this check.

## Isolated PostgreSQL persistence probe

Do not use `fitflow-local_postgres-data` for this probe. Run it only after the
resource check permits one additional PostgreSQL container. Generate a unique
container and named volume; do not remove either after the test:

```powershell
$id = [guid]::NewGuid().ToString('N').Substring(0, 10)
$container = "fitflow-pg-volume-probe-$id"
$volume = "fitflow-pg-volume-probe-$id"
$secretPath = Join-Path $env:TEMP "$container-postgres-password"
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$passwordBytes = New-Object byte[] 32
$rng.GetBytes($passwordBytes)
$password = [Convert]::ToBase64String($passwordBytes)
$rng.Dispose()
[Array]::Clear($passwordBytes, 0, $passwordBytes.Length)
[System.IO.File]::WriteAllText($secretPath, $password, [System.Text.Encoding]::ASCII)
docker volume create $volume
docker run -d --name $container --mount "type=bind,source=$secretPath,target=/run/secrets/postgres-password,readonly" -e POSTGRES_PASSWORD_FILE=/run/secrets/postgres-password -e POSTGRES_DB=recovery_probe -v "${volume}:/var/lib/postgresql/data" postgres:16-alpine
```

Wait until `docker exec $container pg_isready -U postgres -d recovery_probe`
passes. Create a synthetic table and marker row:

```powershell
docker exec $container psql -U postgres -d recovery_probe -v ON_ERROR_STOP=1 -c "CREATE TABLE recovery_probe (id integer PRIMARY KEY, marker text NOT NULL); INSERT INTO recovery_probe VALUES (1, 'synthetic-marker');"
docker exec $container psql -U postgres -d recovery_probe -Atc "SELECT count(*) || ':' || md5(string_agg(id::text || ':' || marker, ',' ORDER BY id)) FROM recovery_probe;"
```

Record the query result, then issue `docker restart $container`. Wait for
readiness again and repeat the exact query. The test passes only if the row
count and checksum match. This container has no published port and uses only
the newly created probe volume; the FitFlow PostgreSQL service and volume
remain untouched.

Do not print the password, add it to `.env`, or include it in logs. After the
restart check, stop the test container but keep it and its volume for
inspection, then remove the specific temporary password file and clear the
PowerShell variables:

```powershell
docker stop $container
Remove-Item -LiteralPath $secretPath -Force
Remove-Variable password, passwordBytes, rng, secretPath
```

If the test stops before verification, keep the password file until the probe
container has been stopped; otherwise its next startup cannot read the
configured password file.

## Scope and known limits

This configuration is for local diagnostics, not production exposure. Prometheus,
Jaeger, and the Collector have no authentication; their host-published ports
must remain bound to loopback. Grafana requires a non-default password. Loki is
reachable only on the Docker network. Promtail needs Docker API access to tail
container stdout and is restricted by configuration to the `fitflow-local` and
`recommendation-service` Compose projects; do not expose Docker's API or this
local stack to an untrusted network.

Gateway/Recommendation OTLP HTTP traces can be checked in Jaeger, but this plan
does not claim a trace through Training/Trains or Kafka/Temporal. Live metrics,
Loki ingestion, trace/log correlation, dependency-failure signals, and
PostgreSQL volume recovery remain unverified until the staged checks are
actually run.
