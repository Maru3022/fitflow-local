# FitFlow - ожидающие runtime-проверки

Дата: 27 ноября 2026.

Этот документ содержит только проверки, которые не выполнены из-за ограниченного disk или требующих отдельного heavy environment.

## Общий blocker

- Свободное место на C: около 1.1 GB.
- Не запускаются Docker image pulls, docker build/save, kind/minikube cluster recreation и длительные k6.
- Existing Docker stacks and volumes must not be deleted.

## Kubernetes full deployment

**Environment:** kind, Docker Desktop or separate local cluster with at least 30 GB free disk and 8 GB RAM.

**Preconditions:**

- `fitflow-integration` cluster with stable contexts.
- Images for Eureka, Trains, Nutrition, Notification, Recommendation, frontend and Elasticsearch.
- Test Secrets and PostgreSQL/Redis/Kafka/Elasticsearch.
- Gateway K8s manifest head with final init/startup changes.

**Command:**

```powershell
kind create cluster --name fitflow-integration --wait 5m
kubectl --context kind-fitflow-integration apply -f k8s
kubectl --context kind-fitflow-integration get pods -A
```

**Expected:** all pods Ready; Services and ingress resolve; persistence survives pod restart.

**Success:** registration/login/protected requests 200, wrong password/invalid JWT 401, Kafka and Saga events delivered once.

**Cleanup:** `kind delete cluster --name fitflow-integration` only after data export. Do not delete Docker Desktop cluster.

**PR:** API Gateway #1, Training-Servive #2, Saga #3.

## Three-broker Kafka

**Environment:** kind StatefulSets or Docker Compose with 3 separate KRaft nodes.

**Preconditions:** separate PVC per broker, stable node names, RF=3, min.insync.replicas=2.

**Command:**

```powershell
kubectl exec kafka-0 -- kafka-topics.sh --bootstrap-server kafka-0.kafka-headless:9092,kafka-1... --create --topic fitflow-saga --partitions 3 --replication-factor 3
```

**Expected:** ISR tracks 3 replicas; producer acks=all and idempotence succeed.

**Success:** stop broker leaves quorum available; restart recovers ISR; no duplicate side effect.

**Cleanup:** delete test topics/pods only, preserve existing volumes.

**PR:** Saga #3 and Training Kafka manifest PR #2.

## Kafka broker and consumer failures

**Environment:** three-broker Kafka plus 2+ consumers in the same consumer group.

**Commands:** topic describe, group describe, scale consumers, stop broker pod, inspect lag and DLT.

**Success:** rebalance completes, offsets committed exactly once, redelivery/DLT does not duplicate business operations.

**Pending:** broker stop, broker recovery, consumer stop/restart, downstream unavailable, redelivery and compensation.

## GitHub Actions and security

**Environment:** GitHub hosted runners.

**Current exact state:**

- Direct Docker Gitleaks/Trivy workflows run on all eight security PR heads.
- Trivy exit 1 was confirmed due findings and SARIF upload succeeded.
- Training_Notification Gitleaks found one leak in git history; exact line/report must be obtained from Gitleaks SARIF/report and secret rotation.
- Trivy 0.69.2 reports findings; image upgrade and remediation remain pending.
- Saga PR #3 trigger fixed to feature/tech branches and retargeted to main; exact run `46029276411` passed test/build/dependency-scan, deploy/docker skipped.
- Trains PR #3 targeting main passed CI.
- Recommendation observability PR #2 passed CI.

## Observability end-to-end

**Environment:** Prometheus, Loki, Grafana, Alloy/promtail, Zipkin/OTel and all service metrics.

**Success:** one register/login/me call visible in metrics, Loki logs and a trace spanning frontend/Nginx/Gateway/Training/PostgreSQL.

**Alert test:** fire one test alert for Gateway 5xx or Kafka lag and verify Alertmanager route.

## PostgreSQL resilience

**Environment:** test PostgreSQL PVC and disposable database.

**Success:** pod restart restores data, Hikari pool recovers, no lost committed write.

## k6 suites

**Environment:** running frontend/Gateway/Training and test data.

**Scripts:**

```powershell
k6 run ./load/fitflow-k6-scenarios.js
k6 run ./load/fitflow-k6-auth.js
k6 run ./load/fitflow-k6-smoke.js
```

**Pending suite:** baseline, average, spike, stress, soak, recovery, Kafka rebalance, broker outage, microservice outage.

**Success thresholds:** document p50/p95/p99, RPS, error rate, CPU/RAM/JVM/GC/Hikari/Kafka lag/recovery time. No threshold is prefilled as a pass before execution.

## Инцидент секретов

- Recommendation-Service accidental commit d0e03b05b76201f687a133f2548ffe0eb89af63b contained frontend/.env; PR #3 closed and branch deleted; clean PR #4 open.
- The accidental file contained only public frontend API configuration by the checked key; no password/token/private-key key was found.
- GitHub PR refs may preserve historical objects even after branch deletion.
- Training_Notification historical spring.mail.password: verify account validity and rotate app password.
