# Local runtime and observability smoke plan

This is a staged, manual smoke plan, not a full Compose launch. It uses a fresh
Compose project name for every run so PostgreSQL, Elasticsearch, and
observability data are isolated from existing FitFlow volumes. Do not run it
until resource headroom is sufficient; the latest assessment is in
`LOCAL_OBSERVABILITY_SMOKE.md`'s resource section below.

Create `.env.smoke` from `.env.smoke.example`, generate a new project ID and
local-only random JWT, gateway, and Grafana secrets. This PowerShell snippet
generates three distinct 256-bit values without printing them:

```powershell
Copy-Item .env.smoke.example .env.smoke
$project = "fitflow-smoke-" + [guid]::NewGuid().ToString("N").Substring(0, 12)
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$secrets = @()
try {
    foreach ($i in 1..3) {
        $bytes = New-Object byte[] 32
        $rng.GetBytes($bytes)
        $secrets += [Convert]::ToBase64String($bytes)
        [Array]::Clear($bytes, 0, $bytes.Length)
    }
} finally {
    $rng.Dispose()
}
$lines = Get-Content .env.smoke.example
$lines = $lines -replace '^SMOKE_PROJECT_NAME=.*', "SMOKE_PROJECT_NAME=$project"
$lines = $lines -replace '^FITFLOW_NETWORK_NAME=.*', "FITFLOW_NETWORK_NAME=${project}_default"
$lines = $lines -replace '^JWT_SECRET=.*', "JWT_SECRET=$($secrets[0])"
$lines = $lines -replace '^INTERNAL_GATEWAY_SECRET=.*', "INTERNAL_GATEWAY_SECRET=$($secrets[1])"
$lines = $lines -replace '^GRAFANA_ADMIN_PASSWORD=.*', "GRAFANA_ADMIN_PASSWORD=$($secrets[2])"
Set-Content -LiteralPath .env.smoke -Value $lines -Encoding ascii
Remove-Variable secrets, rng, lines
```

The `.env.smoke` file is ignored by Git. The example uses sibling checkout paths
available in this workspace;
adjust them if your checkout directories differ. Context paths are relative to
`compose.yaml`; the shared Dockerfile is this checkout's `Dockerfile`, referenced
relative to each service build context. Do not move or copy other worktrees.

Before any start command, run:

```powershell
.\Test-SmokeBuildContexts.ps1
docker compose --env-file .env.smoke -f compose.yaml -f compose.smoke.yaml config --quiet
$compose = @('--env-file', '.env.smoke', '-f', 'compose.yaml', '-f', 'compose.smoke.yaml')
$project = (Get-Content .env.smoke | Where-Object { $_ -match '^SMOKE_PROJECT_NAME=' } | Select-Object -First 1).Split('=', 2)[1]
```

The preflight resolves all four service build contexts and the shared Dockerfile,
checks the Maven manifests, validates the unique volume names against the local
Docker volume inventory, and starts no containers.

The smoke overlay and instructions are a follow-up to FitFlow local-observability
PR #8, not a change to it. Its service dependencies are:

- Training-Service OTLP enablement: https://github.com/Maru3022/Training-Servive/pull/8
- Trains-Service OTLP enablement: https://github.com/Maru3022/Trains-Service/pull/6
- Recommendation observability network/volume isolation, stacked on its PR #16:
  https://github.com/Maru3022/Recommendation-Service/pull/17

## Staged startup and checks

Run commands from this repository root in PowerShell. Confirm that none of the
requested smoke project services already exists or is running; never restart,
stop, or connect this project to an existing FitFlow network or volume. Every
command uses both Compose files and `.env.smoke`. Compose may start declared
dependencies, so only use the explicit service lists below. Do not run
`start.ps1`.

| Stage | Services and dependencies | Readiness check and expected result | Data affected |
|---|---|---|---|
| 1. Infrastructure | `docker compose @compose up -d postgres redis kafka elasticsearch`. | All four report `healthy`; PostgreSQL `pg_isready`, Redis `PING`, Kafka topic listing, and Elasticsearch yellow health pass. | New `<project>_postgres-data` and `<project>_elastic-data`; Redis and Kafka have no named persistence in this Compose file. |
| 2. Eureka | `docker compose @compose up -d eureka-server`. | `/actuator/health/liveness` passes; registry is reachable on the isolated `<project>_default` network. | No volume. |
| 3. Tracing backend | `docker compose @compose up -d jaeger otel-collector`; Collector depends on Jaeger. Start before Gateway. | Jaeger UI `127.0.0.1:16686`, Collector health `127.0.0.1:13133`; OTLP ports 4317/4318 are loopback-only. | Jaeger is ephemeral; Collector is stateless. |
| 4. Gateway | `docker compose @compose up -d api-gateway`; it depends on healthy Redis/Eureka and a started Collector. | `/actuator/health/readiness` returns `UP`; check its Docker health. | No volume. |
| 5. Business services | `docker compose @compose up -d training-service trains-service`; they depend on PostgreSQL, Redis, Kafka, and Eureka. | Liveness checks pass; both register in Eureka; perform only harmless read-only requests through Gateway. | Training schemas use the new `<project>_postgres-data`; no existing FitFlow DB is mounted. |
| 6. Metrics and logs | From Recommendation-Service, run `docker compose --project-name $project --env-file 'D:\FitFlowWorktrees\fitflow-runtime-smoke\.env.smoke' -f docker-compose.observability.yml up -d loki prometheus promtail grafana`. | Grafana/Prometheus respond on loopback, active smoke services and Collector targets are `UP`, and a smoke request is searchable in Loki. The Recommendation scrape target remains down intentionally because that service is not part of this minimal subset. This is a future live check, not a current claim. | `<project>_loki-data`, `<project>_prometheus-data`, `<project>_grafana-data`, `<project>_promtail-positions`; external network is only `<project>_default`. |

Use health checks rather than container state as readiness. After service
registration, query Eureka from inside the isolated network and try the
Gateway discovery routes
`/training-service/actuator/health/readiness` and
`/trains-service/actuator/health/readiness`. If security rejects actuator
routes, use harmless authenticated read-only routes. The existing
`smoke-test.ps1` starts/writes to additional services and is out of scope.

The Training and Trains follow-up branches add Micrometer's OpenTelemetry
bridge and OTLP exporter; the smoke overlay points them, plus Gateway, at the
Collector's OTLP/HTTP receiver. The Collector accepts OTLP and exports OTLP to
Jaeger. Gateway, Training, and Trains use explicit W3C propagation and stable
Spring application names. This is a unified protocol configuration, not proof
of live cross-service traces. Kafka/Temporal event tracing is not included.

## Safe stop

Stop only the services started by this plan, leaving containers and volumes in
place:

```powershell
Push-Location 'D:\FitFlowWorktrees\Recommendation-runtime-smoke'
docker compose --project-name $project --env-file 'D:\FitFlowWorktrees\fitflow-runtime-smoke\.env.smoke' -f docker-compose.observability.yml stop grafana promtail prometheus loki
Pop-Location
docker compose @compose stop api-gateway training-service trains-service eureka-server otel-collector jaeger postgres redis kafka elasticsearch
```

Run the FitFlow stop command from this checkout and the observability stop
command from Recommendation-Service. Keep the same project name and env file.
Do not use `down`, `down -v`, volume removal, or the general `stop.ps1`.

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

## Resource assessment

Read-only snapshot captured on 2026-12-07; recheck immediately before a future
smoke run:

- Host RAM: 31.73 GiB total, 0.58 GiB free at the latest check.
- Docker memory limit: 15.48 GiB. Five existing containers use about 4.2 GiB,
  mostly the existing kind control plane (3.14 GiB) and Elasticsearch (0.87 GiB).
- Disk free: C: 16.22 GiB, D: 514.58 GiB. Docker reports `/var/lib/docker` as
  its root; the backing Windows drive was not independently identified.
- Docker inventory: 24.16 GiB images, 19.69 GiB volumes, 20.22 GiB build cache.
  No cleanup was run.

Planning estimate for the requested runtime (PostgreSQL, Redis, Kafka,
Elasticsearch, Eureka, Gateway, Training, Trains, Jaeger/Collector and the four
observability services) is roughly 4-7 GiB of additional steady-state memory,
with another 2-4 GiB possible during Java/Go image builds. These are estimates,
not enforced limits. Current free RAM is inadequate; defer the run until at
least 12 GiB host RAM is free, Docker has at least 12 GiB of usable headroom
after accounting for existing containers, and the backing Docker disk has
space for image/build growth. The current Docker cap leaves about 11.3 GiB
after observed container use, so it is borderline even before build peaks.
Do not stop existing containers or prune images, build cache, or volumes to
make room.

## Scope and known limits

This configuration is for local diagnostics, not production exposure. Prometheus,
Jaeger, and the Collector have no authentication; their host-published ports
must remain bound to loopback. Grafana requires a non-default password. Loki is
reachable only on the Docker network. Promtail needs Docker API access to tail
container stdout and is restricted by configuration to the `fitflow-local`,
`recommendation-service`, and unique smoke project names; do not expose Docker's
API or this local stack to an untrusted network.

Gateway, Training, Trains, and Recommendation use OTLP with W3C propagation;
the smoke context pins stable Spring application names. Training and Trains
need their separate OTLP enablement branches checked out for image builds.
This wiring is statically configured, not live-verified. Live Prometheus
targets, dashboards, Loki ingestion/search, cross-service trace propagation and
log correlation, dependency-failure diagnostics, and persistent-volume
recovery remain unverified until the staged checks are actually run.
Kafka/Temporal tracing is outside this smoke scope.
