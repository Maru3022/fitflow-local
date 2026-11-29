# FitFlow — architecture checkpoint

## Runtime topology

Nginx -> API Gateway -> domain services

Domain services -> PostgreSQL, Redis, Kafka

Saga Orchestrator -> Temporal Server -> Temporal Workers

PostgreSQL -> Debezium -> Kafka -> FitFlow consumers

Services -> Prometheus/Loki/OTel Collector

OTel Collector -> Jaeger

k6 -> Nginx/Gateway -> services -> observability backends

Toxiproxy -> PostgreSQL/Redis/Kafka proxies -> application recovery

## Storage decision

The current S3-compatible runtime is SeaweedFS. It is not MinIO.
MinIO is not present and must not be reported as implemented.

## Security boundaries

- Internal service identity requires the internal gateway secret.
- Public actuator and identity bypasses remain blocked until merge/runtime review.
- Runtime secrets must come from environment or Kubernetes Secrets.
- No live credential values are stored in repository documentation.
