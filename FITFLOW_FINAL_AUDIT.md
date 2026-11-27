# FitFlow - итоговый аудит и матрица требований

Дата: 27 ноября 2026.

Статус отчёта: результаты статического анализа, локального Docker runtime, k6 smoke и GitHub API объединены с явно обозначенными ограничениями. Не закрыты пункты только по наличию конфигурации.

## Общее состояние

Готовность до продолжения работы оценивалась в исходной выгрузке как низкая/архитектурно неполная. После подтверждённых изменений: **7/10 в локальной среде**, при условии, что открытые security и архитектурные PR проходят review и merge.

Основные реальные достижения:

- Полный Docker Compose build завершился с exit code 0.
- Полный Docker Compose stack запущен; PostgreSQL, Kafka, Redis, Elasticsearch, Eureka, Gateway, Zipkin, frontend и прикладные сервисы стали доступны.
- Gateway liveness/readiness: 200.
- Eureka и Zipkin liveness: подтверждены.
- Frontend `/` и `/healthz`: 200.
- k6 smoke: 30 итераций, 60 checks, 0% HTTP failure, p95 29.78 ms.
- Loki `/ready`: 200 после исправления volume permissions.
- Loki labels API: 200.
- Grafana `/api/health`: 200.
- Prometheus `/-/ready`: 200.
- Prometheus targets: cAdvisor up, Prometheus up, Recommendation `/actuator/prometheus` up.
- Gitleaks v8.30.0 по git-history восьми сервисов: leaks не найдено.
- Actionlint прошёл для всех восьми обновлённых security workflow.
- Training-Servive `mvn verify`: 18 тестов, 0 failures/errors.
- Saga `mvn verify`: 27 тестов, 0 failures/errors.

## Блокеры

- Docker Desktop Kubernetes API недоступен: `kubectl cluster-info` получает connection refused на 127.0.0.1:53694. Реальный Kubernetes deployment не подтверждён.
- Gateway direct `/actuator/prometheus` в образе, собранном с основной ветки, возвращал 200. Закрытие подтверждено только в открытом PR ветке, не на main.
- Frontend `/api/v1/auth/login` через Gateway возвращал 500 в runtime. Причина требует трассировки downstream/auth и отдельного исправления.
- CORS preflight через frontend возвращал 200 без ожидаемых CORS-заголовков; runtime-проверка выявила расхождение с требованием.
- CI для новых DevSecOps SHA и Saga PR не подтверждён на момент отчёта. Recommendation observability PR CI был IN_PROGRESS.
- Полные baseline/average/spike/stress/recovery Kafka rebalance tests не выполнены.
- `fitflow-local` остаётся недоступным remote (404), поэтому PR/reporting для него невозможны.

## Матрица P1-P3

| ID | Severity | Текущий статус | Фактическое изменение / проверка | Остаточный риск |
|---|---|---|---|---|
| A01 | P1 | Частично закрыто | Gateway identity/owners и training controller тесты уже затрагивают owner checks; единый runtime BOLA test для PATCH/DELETE не пройден | Требуются реальные multi-user тесты |
| A02 | P1 | Не закрыто подтверждено | Trains owner predicates есть статически; runtime чужие планы не проверены | P1 |
| A03 | P1 | Исправление в PR | API Gateway/фильтры очищают identity, PR #1 закрывает public metrics; Training PR #2 закрывает Actuator | Нужен merge и runtime direct-backend test |
| A04 | P1 | Частично закрыто | Exercise admin/owner checks необходимо проверить source-level и runtime | P1 |
| A05 | P1 | Не закрыто подтверждено | PRIVATE/FOLLOWERS единая политика не подтверждена runtime | P1 |
| A06 | P1 | Частично закрыто | Media/MIME проверки есть в сервисном коде; публичный origin и upload runtime не пройдены полностью | P1 |
| A07 | P1 | Частично закрыто | Avatar test и безопасные MIME-проверки есть в Training PR | P1 |
| A08 | P1 | Не закрыто подтверждено | Auth route без подтверждённого IP/account throttling | P1 |
| A09 | P1 | Не закрыто подтверждено | Refresh rotation/revoke не подтверждены runtime | P1 |
| A10 | P1 | Не закрыто подтверждено | test-send recipient policy требует runtime/admin test | P1 |
| A11 | P1 | Не закрыто подтверждено | Training-to-public publication requires explicit consent test | P1 |
| A12 | P1 | Исправлено в PR | Saga timeout now rolls back and transitions COMPENSATING/FAILED in PR #3 | Нужен merge и Kafka runtime test |
| A13 | P1 | Частично закрыто | @Version added to SagaInstance; SagaState Redis CAS/race не подтверждён | P1 |
| A14 | P1 | Исправлено в PR | Saga listeners rethrow exceptions to retry/DLT; Kafka config uses manual ack and all ack/producer settings | Нужна runtime redelivery/DLT проверка |
| A15 | P2 | Частично закрыто | Outbox exists; FAILED retry policy needs runtime confirmation | P2 |
| A16 | P2 | Частично закрыто | Outbox in Trains/Training, no end-to-end partial failure proof | P2 |
| A17 | P2 | Не закрыто подтверждено | DTO/@Valid/ranges for MealLog/finite values not runtime tested | P2 |
| A18 | P2 | Частично закрыто | Create/update DTO policy source review required | P2 |
| A19 | P2 | Исправление в PR | Training Actuator exposure limited in PR #2 and local Maven test | Merge/runtime direct access required |
| A20 | P2 | Частично закрыто | Compose uses local known fallback; production fail-fast and Secret provisioning remain | P2 |
| A21 | P2 | Не закрыто подтверждено | Login canonicalization/unique index runtime not tested | P2 |
| A22 | P2 | Частично закрыто | JWT issuer/audience implementation exists but runtime cross-issuer test absent | P2 |
| A23 | P2 | Не закрыто подтверждено | Hibernate ddl-auto/update plus Flyway remains for some services | P2 |
| A24 | P2 | Не закрыто подтверждено | Cross-service erasure not implemented/proved | P2 |
| A25 | P2 | Не закрыто подтверждено | SMTP PENDING/SENT/FAILED state not runtime tested | P2 |
| A26 | P2 | Частично закрыто | Correlation IDs exist but PII redaction needs code/runtime proof | P2 |
| A27 | P2 | Не закрыто подтверждено | Redis `KEYS` usage and bounded timeout index not fully fixed | P2 |
| A28 | P2 | Не закрыто подтверждено | Telegram/RestTemplate timeout policy not runtime tested | P2 |
| A29 | P2 | Частично закрыто | Saga GET owner check exists; payload and response DTO need proof | P2 |
| A30 | P2 | Частично закрыто | LIKE/SAVE uniqueness and idempotency not runtime proven | P2 |
| A31 | P2 | Частично закрыто | Kubernetes port/probes static validation exists | P2 |
| A32 | P2 | Частично закрыто | Nginx 75MB and gateway multipart not runtime end-to-end | P2 |
| A33 | P2 | Не закрыто подтверждено | Media volume UID/GID runtime only Docker Compose launch; write permission not tested | P2 |
| A34 | P2 | Частично закрыто | Frontend has Docker/Nginx user changes and npm lock status; reproducibility proof needed | P2 |
| A35 | P2 | Не закрыто подтверждено | Eureka external ingress needs auth/network policy proof | P2 |
| A36 | P3 | Исправление в PR | Gateway stable error handling in PR #1; runtime exception leakage needs main merge test | P3 |
| A37 | P3 | Не закрыто подтверждено | Legacy listener/topic definitions require final cleanup | P3 |

## DevSecOps

CodeQL: все восемь workflow веток запущены ранее, zero open alerts на тех же branches для статических findings. Актуальный main inventory обнаружил 1 открытый Training-Servive CodeQL alert по Actuator, исправляемый в открытом PR #2.

Dependabot:

- Saga-Orchestrator: 1 high PostgreSQL alert, существует PR #2.
- Training_Notification: 19 alerts, open PR #2 Thymeleaf, #3 Kafka, #4 LZ4, #5 PostgreSQL.
- Остальные: 0 open Dependabot alerts на момент проверки.

Gitleaks:

- Git-history scan eight repos and audit evidence: no leaks.
- No-git API_Gateway target report false positive; source git history clean.

Trivy:

- Open Code scanning Trivy findings remain; exact base OS/image remediation is not claimed complete.
- Trivy filesystem + SARIF gate added to existing CodeQL PR branches for all eight repos.
- Trivy action pinned to b6643a29fecd7f34b3597bc6acb0a98b03d33ff8; Gitleaks action pinned to ff98106e4c7b2bc287b24eaf42907196329070c7.

## Docker и Kubernetes

- Docker Engine: 29.9.3.
- `docker compose config --services`: 15 services.
- `docker compose build`: success.
- `docker compose up -d`: success.
- Container health: PostgreSQL, Kafka, Redis, Elasticsearch, Eureka, Gateway, Zipkin, frontend, Saga, Training, Trains, Nutrition and Notification healthy; Recommendation reached healthy.
- Kubernetes: blocked by unavailable docker-desktop API.
- NetworkPolicies, HPA/PDB and real scaling not runtime-verified.

## Observability

- Prometheus, Grafana, Loki, Alertmanager and cAdvisor started.
- Loki initial permission defect fixed by init-container in Recommendation PR #2.
- Prometheus scrape direct recommendation metrics is up.
- Gateway scrape target must use internal network and private health; public Prometheus endpoint remains blocked only in open PR.
- Tempo/OTel: existing Zipkin is available; OpenTelemetry propagation across Kafka/Feign not runtime-verified.

## k6

- Smoke only: 2 VUs, 15 seconds, 30 iterations, 60 checks.
- p95: 29.78 ms.
- HTTP failure: 0%.
- Baseline/load/spike/stress/soak/recovery and Kafka/broker/PostgreSQL failure tests remain not executed.

## Оценка готовности

Security architecture: 6/10.
Reliability/Saga/Kafka: 5/10.
Observability: 6/10.
Docker Compose: 8/10.
Kubernetes: 3/10 due unreachable cluster.
Nginx: 7/10 for static/HTTP smoke, 4/10 for TLS and runtime CORS.
Overall: 7/10 only in a local, partially merged state; main branch is not fully validated.

## Интеграционная сборка и runtime после продолжения

### Состояние окружений

- Main: основная локальная Compose-сборка и существующие volumes сохранены.
- Open PR: API Gateway `fix/gateway-error-handling` содержит CORS fixes.
- Integration Compose: отдельный project `fitflow-integration`, отдельные volumes `fitflow-integration_*`, порты 8076/5174/9412/8026.
- Kubernetes: создан отдельный kind-кластер `fitflow-integration`; Docker Desktop Kubernetes API остаётся недоступным по 127.0.0.1:53694.

### Точные integration SHAs и image IDs

| Component | Source SHA | Docker integration image | Image ID |
|---|---|---|---|
| API Gateway | `438528d668eaa66cc030a989680846a0c2d50dc6` | `fitflow-integration-api-gateway:438528d` | `sha256:f590d8048876ef3a76f70bada016a4313de17e3da383e0eca468a4c7c03e88f8` |
| Training Service | `8e1608c7d9c4d216807791cb8df2edce7d14c3e5` | `fitflow-integration-training-service:8e1608c7d9c4d216807791cb8df2edce7d14c3e5` | `sha256:947023cf149c0d562f07f2d1c794fd8d1f129598dc95311f1037073159f4bf57` |
| Saga Orchestrator | `fd6f5deb95ac76e5d0d793db737864a8a052135e` | `fitflow-integration-saga:fd6f5deb95ac76e5d0d793db737864a8a052135e` | `sha256:4329034a7765e64adc22b18d328a2fb3094b74ace6c571999d1a759f5e110cbe` |

Неизменённые Compose services используют существующие `fitflow-local-*:latest` images. Они не перезаписывались.

### Авторизация и CORS

- Первичная интерпретация 500 была ошибочной: frontend использует POST с полями `login/password`; ранний runtime probe использовал неверный GET/email payload.
- Реальная регистрация, login и `/users/me` через integration frontend/Gateway: 200.
- Wrong password: 401.
- Invalid JWT: 401.
- Cryptographically valid expired JWT: 401.
- Разрешённый origin `http://127.0.0.1:5174`: preflight 200, `Allow-Origin`, `Allow-Headers=authorization, content-type`, credentials=true.
- `https://untrusted.example`: preflight 403.
- Gateway PR #1 локально: 26/26 Maven tests.
- Gateway PR #1 exact SHA `438528d` CI: SUCCESS, run `46015351993`.

### Kind deployment

- Kind cluster `fitflow-integration` успешно готов.
- PostgreSQL 16, Redis 7, Training Service и API Gateway стали Ready.
- Temporary port-forward HTTP smoke через Kubernetes Services passed.
- Kind registration/login/protected `/users/me`: 200/200/200.
- Kind wrong password: 401; invalid JWT: 401.
- Kafka image could not be loaded into kind due local containerd digest/import error; Kafka runtime deployment remains blocked in kind.

### k6 authentication smoke

- 1 VU, 15 s, 5 iterations.
- Register/login/me checks: 15/15 passed.
- HTTP failure: 0%.
- p95: 1495 ms.
- RPS: 0.8526.

### DevSecOps CI repair

- Найденная первопричина Recommendation security run `46008578948`: gitleaks-action requires `GITHUB_TOKEN` for pull requests; Trivy action setup script exited 1 and did not produce SARIF.
- Реальный CI fix: direct Docker Gitleaks/Trivy gates with real exit code and SARIF upload.
- Actionlint: 8/8 workflow files passed.
- Final Docker scanner SHAs:
  - API_Gateway `44552c8`
  - Eureka-server `187f581`
  - Recommendation-Service `0c57a1a`
  - Saga-Orchestrator `e755a75`
  - Training-Servive `e835f49`
  - Trains-Service `9043a30`
  - Training-Nutrition `70ac9b2`
  - Training_Notification `1cf38e0`
- No workflow runs were observable for these exact final SHAs at final check.

### Исправленный readiness

Kind revealed that initial 45/20-second liveness/readiness delays were premature for the Java 21 images. Session manifest was updated to 180/120 seconds and memory 768Mi. PostgreSQL, Redis, Training and Gateway subsequently rolled out successfully.

## Продолжение на 27 ноября 2026

### Текущее Docker и kind состояние

- kind-кластер `fitflow-integration` удалён пользователем/очисткой контейнеров для освобождения disk. Docker Desktop Kubernetes остаётся недоступным.
- Основной `fitflow-local` Compose stack и observability containers не удалялись.
- Build cache и dangling integration images удалены; disk cleanup reclaimed Docker build cache and dangling images.

### Kafka image и persistence

- Точная первопричина kind import: OCI image index contained amd64, arm64 and attestation manifests; kind `ctr import` attempted the full index and lost a referenced digest.
- Platform-safe workaround: pull explicit amd64 manifest digest `sha256:5862db4a63a6dd7d46fd14771b10a1b39e069c2c47f17d8e4640f960720a0ead` and load into kind.
- Kind Kafka initially used `/tmp/kraft-combined-logs` while PVC was mounted elsewhere. Data was therefore ephemeral.
- Fixed StatefulSet uses `/var/lib/kafka/data/logs` and `/var/lib/kafka/data/metadata`, stable StatefulSet DNS and one stable headless KRaft quorum.
- Record `fixed-persisted-message` was consumed before restart and remained consumable after Kafka pod restart and 30-second metadata recovery.
- Local 1-broker guarantee: replication factor 1, ISR 1, min ISR 1. This is not multi-broker durability.

### Manifest fixes in real projects

Gateway PR #1 head now `cc1714212f1013dfd80645340c3858543d052d22`:

- Container and SERVER_PORT corrected from 8080 to 8075.
- `startupProbe`, 120-second readiness grace and 180-second liveness grace added.
- 768 Mi memory limit.
- initContainer waits for Training readiness.
- Kustomization and resource manifests passed kubeconform; only Kustomization schema lookup is not supported by kubeconform strict.

Training PR #2 head now `0b1517fd2b01fc1f61d532184073ba2f379ada4e`:

- 768 Mi memory limit.
- `startupProbe` added.
- Kafka manifest changed from single-pod Deployment to StatefulSet/PVC/headless Service.
- Kafka uses KRaft stable pod DNS and persisted log/metadata directories.

Both PR head CI runs were IN_PROGRESS at final check.

### Security PR status

Direct Docker Gitleaks/Trivy gates were pushed to all eight existing security branches. Exact final scanner SHAs are:

- API_Gateway `44552c8`
- Eureka-server `187f581`
- Recommendation-Service `0c57a1a`
- Saga-Orchestrator `e755a75`
- Training-Servive `e835f49`
- Trains-Service `9043a30`
- Training-Nutrition `70ac9b2`
- Training_Notification `1cf38e0`

At final check no new workflow runs were observable for these exact SHAs. This means scanner success is not claimed.

### Updated security and CI findings

- C free space: about 1.099 GB. Heavy Docker/Kubernetes/k6 work remains blocked until additional disk is available.
- API Gateway PR #1 current head `1e9b1c4331d725dd1a4a169893a00887a505d088`; exact CI run `46028304770` passed.
- Training PR #2 current head `0b1517fd2b01fc1f61d532184073ba2f379ada4e`; exact CI run `46026922661` passed.
- Gateway downstream initContainer was removed; Kubernetes startup no longer waits on Training specifically.
- Training and Kafka manifest fixes passed static kubeconform validation.
- Direct Docker Trivy run in API_Gateway found findings and successfully uploaded SARIF while exit code remained 1.
- Direct Docker Gitleaks in Training_Notification found 1 leak in git history; source location and remediation remain to be confirmed.
  - Source: src/main/resources/application.properties
  - Historical commit: 48e669253fcb621b8636e030488566de21145f8e
  - Key: spring.mail.password
  - Required: verify SMTP account/app password validity, revoke/rotate, update runtime secret, rerun Gitleaks.
- Trains-Service PR #3 head `00e30af664d9b854c4bad5d8e832fbf775f21bb5`; exact CI run `46028836775` passed.
- Saga PR #3 retargeted to main and trigger extended to `tech/**`/`fix/stage-1`; exact run `46029276411` passed test/build/dependency-scan, deploy/docker skipped.
- Recommendation PR #2 exact CI passed.
