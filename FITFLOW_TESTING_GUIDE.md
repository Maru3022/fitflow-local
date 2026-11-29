# FitFlow — testing guide

## Unit and build

Run each service's Maven or Gradle verification in its own worktree.

## Integration

- Auth through Nginx/Gateway.
- S3 `S3ObjectStorageServiceIT` against SeaweedFS.
- Toxiproxy PostgreSQL/Redis/Kafka fault suite.
- Debezium outbox insert and Kafka consume.

## Load

- k6 smoke.
- k6 load.
- k6 stress/spike/soak only in isolated environments.
- Record machine-readable JSON and p50/p90/p95/p99.

## Observability

Verify Prometheus targets, Loki labels/logs, Grafana dashboards and Jaeger traces.

## Kubernetes

Verify readiness, pod restart, rolling update, rollback and recovery in a separate kind cluster.
