# FitFlow - RUNBOOK

## Docker Compose

```powershell
Set-Location .
docker compose -f compose.yaml config
docker compose -f compose.yaml build
docker compose -f compose.yaml up -d
docker compose -f compose.yaml ps
docker compose -f compose.yaml logs --tail=200 api-gateway
```

Не запускайте `down -v` или удаляйте volume. Для остановки test stack:

```powershell
docker compose -f compose.yaml stop
```

Основные local endpoints:

- Frontend: http://127.0.0.1:5173
- Gateway: http://127.0.0.1:8075
- Eureka: internal Docker network
- Zipkin: http://127.0.0.1:9411
- Mailpit: http://127.0.0.1:8025

## Kubernetes

Docker Desktop Kubernetes не использовался как активный cluster в финальном test: kubeconfig pointed to unavailable 127.0.0.1:53694.

Создать отдельный kind cluster:

```powershell
kind create cluster --name fitflow-integration --wait 3m
kubectl --context kind-fitflow-integration get nodes
```

Не удаляйте Docker Desktop cluster и volumes.

Остановить только kind test cluster после завершения:

```powershell
kind delete cluster --name fitflow-integration
```

## Secrets

Ниже имена переменных, значения не требуется хранить в Git:

- `JWT_SECRET`
- `INTERNAL_GATEWAY_SECRET`
- `SPRING_DATASOURCE_USERNAME`
- `SPRING_DATASOURCE_PASSWORD`
- `SPRING_DATA_REDIS_PASSWORD`
- Kafka/SASL credentials, если включены
- SMTP/Telegram credentials
- Object storage credentials

Проверить Secret reference без вывода values:

```powershell
kubectl --context kind-fitflow-integration -n fitflow-integration get secrets
kubectl --context kind-fitflow-integration -n fitflow-integration get deployments -o wide
```

## Kafka KRaft

Для local Compose:

- stable `CLUSTER_ID`
- persistent `kafka-data:/var/lib/kafka/data`
- `KAFKA_LOG_DIRS=/var/lib/kafka/data/logs`
- `KAFKA_METADATA_LOG_DIR=/var/lib/kafka/data/metadata`

Для K8s:

- use StatefulSet
- use stable headless Service
- use PersistentVolumeClaim
- one broker local profile: replication factor 1, ISR/min ISR 1
- multi-broker production profile requires 3 stable pod names, replication factor 3, min ISR 2

Verified in kind before cluster cleanup:

```text
Kafka pod image load: explicit amd64 digest sha256:5862db...
Kafka persistence: fixed-persisted-message survived pod restart
Topic offset before/after: topic returned to latest offset after metadata recovery
```

## Observability

Start the Recommendation observability stack:

```powershell
Set-Location ../Recommendation-Service
docker compose -f docker-compose.observability.yml up -d
```

Endpoints:

- Prometheus: http://127.0.0.1:9090
- Grafana: http://127.0.0.1:3000
- Loki: http://127.0.0.1:3100
- Alertmanager: http://127.0.0.1:9093

Grafana provisioning is under `monitoring/grafana`.

Prometheus targets:

```powershell
Invoke-RestMethod http://127.0.0.1:9090/api/v1/targets
```

Loki readiness and labels:

```powershell
Invoke-WebRequest http://127.0.0.1:3100/ready
Invoke-RestMethod http://127.0.0.1:3100/loki/api/v1/labels
```

Gateway metrics must remain internal. Do not expose `/actuator/**` publicly.

## k6

Existing reusable basic script is in session storage. Run only against test environment:

```powershell
k6 run ./load/fitflow-k6-smoke.js
```

Authenticated kind script:

```powershell
k6 run ./load/fitflow-k6-auth.js
```

Authenticated k6 requires kind Gateway port-forward:

```powershell
kubectl --context kind-fitflow-integration -n fitflow-integration port-forward service/api-gateway 8077:8075
```

## Recovery

Stop test containers without removing volumes:

```powershell
docker compose -p fitflow-integration stop
```

Delete only fitflow-integration kind cluster after test:

```powershell
kind delete cluster --name fitflow-integration
```

Do not use `docker volume prune`, `docker system prune --volumes`, `git reset --hard`, or force push.

## Safe disk check

```powershell
Get-PSDrive C | Select-Object Used,Free
docker system df
docker volume ls
docker ps -a
docker system df -v
```

Do not delete Docker volumes or remove `fitflow-local-*`, `recommendation-service-*`, or `fitflow-integration-*` resources. Before deleting only dangling, explicitly verified images/containers, preserve:

- PostgreSQL volumes
- Elasticsearch volume
- media volume
- Loki/Grafana/Prometheus volumes
- existing project worktrees
- stopped containers that may belong to user applications
