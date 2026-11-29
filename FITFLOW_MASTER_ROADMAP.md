# FitFlow — master roadmap реализации

## Завершено

1. Docker Compose baseline и auth через Nginx.
2. Toxiproxy fault/recovery suite локально и в PR.
3. Temporal server, UI, Saga worker, real workflow and idempotency runtime.
4. Debezium init/bootstrap fix, running connector and Kafka outbox event.
5. S3-compatible SeaweedFS integration tests and architecture decision.

## Текущая очередь

1. Исправить k6 exact-source checkout и Jaeger trace verification.
2. Завершить OTel cross-service HTTP/Kafka trace correlation.
3. Закрыть Prometheus/Grafana/Loki runtime chain.
4. Создать и проверить Helm umbrella charts.
5. Создать kind cluster и full Kubernetes deployment.
6. Добавить Terraform plan-only modules for local infrastructure.
7. Добавить Argo CD Applications and ApplicationSets.
8. Провести full E2E/resilience/security audit.

## External blockers

- SMTP and Telegram credentials require credential-owner action.
- Trivy DB/network availability must support reliable image gates.
- Terraform apply and cloud resources require separate approval.
