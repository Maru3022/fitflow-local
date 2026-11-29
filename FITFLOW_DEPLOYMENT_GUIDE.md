# FitFlow — deployment guide

## Local Docker Compose

```powershell
cd C:\Users\user\IdeaProjects\fitflow-local
docker compose -f compose.yaml config
docker compose -f compose.yaml up -d --wait --wait-timeout 480
docker compose -f compose.yaml ps
```

Do not use `down -v`, volume prune or system prune.

## Health endpoints

- Frontend: http://127.0.0.1:5173/healthz
- Gateway: http://127.0.0.1:8075/actuator/health/readiness
- Zipkin: http://127.0.0.1:9411/health
- Mailpit: http://127.0.0.1:8025/

## Isolated Temporal

Use the existing `tech/temporal` PR worktree and `compose.temporal.yml`.

## Isolated Debezium

Use the existing `tech/debezium` PR worktree and `compose.debezium.yml`.

## Kubernetes

Use a separate kind cluster and do not delete existing Docker Desktop volumes.
