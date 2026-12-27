# Local runtime and observability smoke plan

This is a staged, manual smoke plan, not a full Compose launch. It uses a fresh
Compose project name for every run so PostgreSQL, Elasticsearch, and
observability data are isolated from existing FitFlow volumes. Do not run it
until a fresh resource preflight supports the expected runtime and build peaks.
`runtime-manifest.json` pins repository branches/SHAs, images, required
environment variables, compatibility notes, and every planned named volume.

The root `.env.example` contains local-development settings and is not the
smoke environment. Copy `.env.smoke.example` to `.env.smoke`, then replace all
placeholder values with fresh values. The preflight rejects blank, placeholder,
short, or reused secrets and never prints their values. Do not use these
credentials outside the isolated local smoke.

Create `.env.smoke` from `.env.smoke.example`, generate a new project ID and
local-only random JWT, gateway, PostgreSQL, and Grafana secrets. This PowerShell
snippet generates four distinct 256-bit values without printing them:

```powershell
Copy-Item .env.smoke.example .env.smoke
$project = "fitflow-smoke-" + [guid]::NewGuid().ToString("N").Substring(0, 12)
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$secrets = @()
try {
    foreach ($i in 1..4) {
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
$lines = $lines -replace '^SMOKE_POSTGRES_PASSWORD=.*', "SMOKE_POSTGRES_PASSWORD=$($secrets[2])"
$lines = $lines -replace '^GRAFANA_ADMIN_PASSWORD=.*', "GRAFANA_ADMIN_PASSWORD=$($secrets[3])"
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
$project = (Get-Content .env.smoke | Where-Object { $_ -match '^SMOKE_PROJECT_NAME=' } | Select-Object -First 1).Split('=', 2)[1]
docker compose --env-file .env.smoke -f compose.yaml -f compose.smoke.yaml config --quiet
$recommendation = '..\Recommendation-runtime-smoke\docker-compose.observability.yml'
docker compose --project-name $project --env-file .env.smoke -f $recommendation config --quiet
$compose = @('--env-file', '.env.smoke', '-f', 'compose.yaml', '-f', 'compose.smoke.yaml')
```

The preflight reads the manifest and verifies all build-context branches and
exact SHAs, clean worktrees, Maven manifests, the shared Dockerfile checkout,
Compose interpolation, and both Compose volume/network models. It rejects
existing smoke-name collisions and any attempt to mount an existing FitFlow,
audit, integration, or Recommendation volume. It starts no containers, creates
no volumes, and builds or pulls no images. Keep both Compose config checks
before any manual startup command.

The smoke overlay and instructions are a follow-up to FitFlow local-observability
PR #8, not a change to it. Its service dependencies are:

- Training-Service OTLP enablement: https://github.com/Maru3022/Training-Servive/pull/8
- Trains-Service OTLP enablement: https://github.com/Maru3022/Trains-Service/pull/6
- Recommendation observability network/volume isolation, stacked on its PR #16:
  https://github.com/Maru3022/Recommendation-Service/pull/17

The pinned Eureka checkout is
`Maru3022/Eureka-server@feat/boot4-eureka-compatible`,
`7d39a84c0b3e96b37711b3ec3886780b0ac4e255` (Spring Boot 4.0.10 / Spring Cloud
2025.1.5). The older migration branch/commit was removed, so the runtime manifest
now pins the surviving compatibility branch. The local checkout directory can
retain the name `Eureka-server-spring-boot-4-migration`; the preflight verifies
repository SHA and a clean worktree rather than relying on that local directory name. The pinned Gateway client is Boot 3.5.14 / Cloud 2025.0.3. These are
separate applications, but interoperability across these release trains has
not been demonstrated. More importantly, the pinned Training-Service and
Trains-Service POMs do not declare Eureka client dependencies; Compose
`EUREKA_*` environment values do not prove registration. Treat service
registration as blocked until dependencies are present and a live registry
check succeeds. No service is automatically advanced to a newer main branch.

### Prepare the pinned dependency worktrees

For each application and supporting repository, fetch the recorded commit and check it
out at that exact SHA. This detached-HEAD workflow remains reproducible if a branch
tip later moves:

```powershell
git -C ..\Eureka-server-spring-boot-4-migration fetch origin feat/boot4-eureka-compatible
git -C ..\Eureka-server-spring-boot-4-migration checkout --detach 7d39a84c0b3e96b37711b3ec3886780b0ac4e255
```

Use the branch and SHA in `runtime-manifest.json` for every other checkout. The
preflight accepts either the exact named branch at the exact SHA or a detached
checkout at the exact SHA; it rejects a different branch, commit, or dirty worktree.

## Planned volume inventory

Every listed volume name is prefixed by the fresh smoke project ID. The
preflight requires all seven names to be absent before startup and rejects
mounts to the protected existing volume prefixes.

| Volume name | Owner | Data | New per run |
|---|---|---|---|
| `<project>_postgres-data` | PostgreSQL | Smoke databases only | Yes |
| `<project>_elastic-data` | Elasticsearch | Smoke indices only | Yes |
| `<project>_media-data` | Recommendation-Service, not started by the selected stages | Uploads if explicitly started | Yes |
| `<project>_loki-data` | Loki / loki-init | Smoke log chunks and index | Yes |
| `<project>_prometheus-data` | Prometheus | Smoke time series | Yes |
| `<project>_grafana-data` | Grafana | Smoke Grafana state | Yes |
| `<project>_promtail-positions` | Promtail | Smoke log tail positions | Yes |

Redis, Kafka, Jaeger, and the OTel Collector have no named persistent volume in
these Compose models. None of the above map to `fitflow-local_*` or
`recommendation-service_*`.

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

Most recent read-only snapshot, 2026-12-07 around 19:07 local:

- Host RAM: 31.73 GiB total, about 1.00 GiB free. This is insufficient to start the
  smoke; no existing container was stopped.
- Docker memory limit: 15.48 GiB. Five existing containers were running and
  `docker stats --no-stream` showed about 4.17 GiB total, including the existing
  kind control plane (3.16 GiB) and Elasticsearch (0.87 GiB).
- Docker data root reports `/var/lib/docker` inside Docker Desktop's WSL VM. Its
  backing virtual disk is
  `C:\Users\user\AppData\Local\Docker\wsl\disk\docker_data.vhdx` (file length
  58.29 GiB); C: had 16.20 GiB free. Docker's virtual filesystem did not expose
  a separate `df` mount for `/var/lib/docker`, so C: free space is the
  conservative host-side capacity signal.
- D: had 514.58 GiB free. Docker inventory reported 24.16 GiB images, 19.68 GiB
  volumes, and 20.22 GiB build cache. No cleanup was performed.
- The previous 4-7 GiB runtime and 2-4 GiB build estimates, and the earlier
  12 GiB RAM threshold, were planning assumptions, not measured requirements.
  No safe minimum has been established. Measure service startup and build peaks
  in an approved isolated run before adopting a fixed threshold.

## Exact repeat-preflight algorithm

1. **Do not start, stop, build, pull, prune, or restart anything.** Capture the
   read-only resource checklist above, including the backing C: free space.
   If any required capacity is unknown or insufficient for the planned runtime
   plus separate sequential builds, stop here.
2. Verify each checkout is at the exact repository and SHA recorded in
   `runtime-manifest.json`; do not advance any branch to `main`. Named checkouts
   must use the pinned branch. Detached-HEAD checkouts are accepted only when
   their SHA matches exactly, so a branch may move or be deleted without
   changing the smoke input. The preflight refuses dirty build contexts.
3. If `.env.smoke` does not exist, create it from `.env.smoke.example`, generate
   a unique `fitflow-smoke-<12 lowercase hex>` project ID and four independent
   local secrets, and set `FITFLOW_NETWORK_NAME` to
   `<project>_default`. Never display or commit the secret values.
4. Run `.\Test-SmokeBuildContexts.ps1`. It runs only `docker compose config`,
   resolves the build paths and pinned Git revisions, reads Docker volume and
   network inventories, and verifies all declared/mounted volume names against
   the manifest. It fails on collisions or any protected-volume attachment.
5. Review the printed results and confirm the seven planned volume names are
   all new and that `fitflow-local_*`, `fitflow-integration_*`, FitFlow audit,
   and `recommendation-service_*` volumes are not mounted.
6. Repeat `docker compose ... config --quiet` for both Compose models if any
   input changed. This still does not start containers or create volumes.
7. Leave the runtime stopped unless a later, separately approved run has
   sufficient measured resource headroom. The current snapshot fails this
   gate. A passing static preflight is not authorization to start services.

### Repeatable read-only resource checklist

Run immediately before considering the smoke. These commands do not start or
stop containers and do not clean Docker data:

```powershell
$os = Get-CimInstance Win32_OperatingSystem
[pscustomobject]@{
    TotalRAMGiB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
    FreeRAMGiB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
}
docker info --format 'DockerMemoryLimit={{.MemTotal}} Root={{.DockerRootDir}}'
docker stats --no-stream
docker ps --format 'table {{.Names}}`t{{.Image}}`t{{.Status}}'
Get-PSDrive C,D -PSProvider FileSystem |
    Select-Object Name,@{n='FreeGiB';e={[math]::Round($_.Free/1GB,2)}}
Get-Item "$env:LOCALAPPDATA\Docker\wsl\disk\docker_data.vhdx" |
    Select-Object FullName,Length
docker system df
```

Budget RAM against the currently running workloads plus measured peak runtime
startup; separately budget sequential image builds (never build all services
simultaneously). Budget disk against C: free space because that drive backs the
Docker VHDX. If either budget is unknown or insufficient, stop at preflight.
Never stop unrelated containers or prune images, cache, or volumes to make room.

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
