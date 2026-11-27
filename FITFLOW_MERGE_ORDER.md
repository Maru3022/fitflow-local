# FitFlow - порядок merge открытых PR

Все merge выполняются вручную только после успешного review и проверок exact head SHA. Автоматический merge не выполнялся.

## 1. Training-Servive

PR: https://github.com/Maru3022/Training-Servive/pull/2

- Branch: `fix/internal-service-security`
- Final known security SHA: `8e1608c7d9c4d216807791cb8df2edce7d14c3e5`
- Why first: закрывает exposed management endpoints и credentials.
- Before merge: подтвердить exact head CI; Secrets/JWT_SECRET и datasource operator-provisioned.
- Conflict risk: Actuator, application.properties, manifests.

Затем PR #3 Security workflow после отдельной review и exact CI.

## 2. API Gateway

PR: https://github.com/Maru3022/API_Gateway/pull/1

- Branch: `fix/gateway-error-handling`
- Current integration SHA: `438528d668eaa66cc030a989680846a0c2d50dc6`
- Why second: identity headers, error handling, CORS и public management exposure.
- Before merge: CI already SUCCESS for `438528d`, run `46015351993`.
- Required env: `JWT_SECRET`, `INTERNAL_GATEWAY_SECRET`, explicit direct/lb service URIs.
- Conflicts: application.yml, SecurityConfig, error handling and filters.

Затем PR #2 DevSecOps security workflow.

## 3. Saga-Orchestrator

PR #3: https://github.com/Maru3022/Saga-Orchestrator/pull/3

- Branch: `tech/kafka-reliability`
- SHA: `fd6f5deb95ac76e5d0d793db737864a8a052135e`
- Local Maven: 27 tests, 0 failures/errors.
- Before merge: verify exact GitHub Actions SHA and runtime Kafka/DLT scenario.
- Required env: PostgreSQL, Redis, Kafka, internal gateway secret.
- Conflict risk: merge with existing PostgreSQL Dependabot PR #2.

Recommended dependency merge order:

1. PostgreSQL 42.7.12 PR #2.
2. Saga Kafka reliability PR #3.
3. Saga CodeQL/DevSecOps PR #1.

## 4. Training_Notification

PRs:

- #2 Thymeleaf: https://github.com/Maru3022/Training_Notification/pull/2
- #3 Spring Kafka: https://github.com/Maru3022/Training_Notification/pull/3
- #4 LZ4: https://github.com/Maru3022/Training_Notification/pull/4
- #5 PostgreSQL: https://github.com/Maru3022/Training_Notification/pull/5
- #1 CodeQL/DevSecOps.

Merge dependency updates only after exact PR-head CI. Avoid merging duplicates together until Maven effective dependencies are verified. CodeQL/DevSecOps PR should follow dependency fixes to avoid stale alert baseline.

## 5. Recommendation-Service

PR #2: https://github.com/Maru3022/Recommendation-Service/pull/2

- SHA: `2ffe5ed55aa7509f17c79500bb66ffafc9c50c2f`
- CI exact head: SUCCESS, run `46013201873`.
- Add Loki init permissions and external FitFlow network.
- Required existing `loki-data`, `prometheus-data`, `grafana-data`; no existing data deletion.
- Loki and Prometheus runtime were confirmed before merge.

Then Recommendation CodeQL/DevSecOps PR #1.

## 6. Remaining services

Merge each existing CodeQL/DevSecOps PR after exact head Docker Gitleaks/Trivy/SARIF CI succeeds:

- Eureka-server #1
- Trains-Service #1
- Training-Nutrition #1
- Training_Notification #1
- API_Gateway #2
- Training-Servive #3
- Saga-Orchestrator #1
- Recommendation-Service #1

## Post-merge verification

For every merge:

1. Check exact new main SHA.
2. Rerun CI and CodeQL for that SHA.
3. Recheck open Dependabot and code-scanning alerts.
4. Rebuild Docker image for exact SHA.
5. Repeat CORS/preflight through real frontend origin.
6. Repeat registration/login/me/wrong-password/invalid/expired JWT.
7. Repeat `/actuator/health` and private `/actuator/prometheus`.
8. Recheck kind and Compose.

## Required Secrets

- `JWT_SECRET`
- `INTERNAL_GATEWAY_SECRET`
- PostgreSQL username/password
- Redis password if enabled
- Kafka/Schema credentials if enabled
- SMTP/Telegram credentials for notification
- Storage credentials if S3-compatible storage is introduced

No production Secret values should be committed.

## Актуальные heads после продолжения

1. API Gateway PR #1 head: `1e9b1c4331d725dd1a4a169893a00887a505d088`, CI passed at run `46028304770`.
2. Training-Servive PR #2 head: `0b1517fd2b01fc1f61d532184073ba2f379ada4e`, CI passed at run `46026922661`.
3. Saga PR #3 head: `53859d9`, exact run `46029276411` passed test/build/dependency-scan, deploy/docker skipped.
4. Recommendation PR #2 head: `2ffe5ed55aa7509f17c79500bb66ffafc9c50c2f`, CI passed.
5. Trains PR #3 head: `00e30af664d9b854c4bad5d8e832fbf775f21bb5`, CI passed at run `46028836775`.
6. Security direct scanner branches: Trivy findings and SARIF upload confirmed; Training_Notification Gitleaks leak confirmed. Full remediation and exact security gate remain open.
