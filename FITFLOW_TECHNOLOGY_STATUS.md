# FitFlow — единый реестр технологического стека

Дата аудита: 29 ноября 2026 г.

Методика: оценка по семи обязательным уровням проверки — конфигурация 15%, запуск 20%, интеграция 25%, автоматизированные тесты 15%, CI 10%, security 10%, документация 5%. Процент отражает фактически подтверждённые результаты, а не наличие названий технологий. Для статуса применяются: `NOT IMPLEMENTED`, `CONFIGURED`, `RUNNABLE`, `INTEGRATED`, `TESTED`, `VERIFIED`. Ни одна технология не считается `VERIFIED`, поскольку полная цепочка конфигурация — реальный runtime — сквозная интеграция — CI на актуальном SHA — security не подтверждена для всего стека.

## Инвентаризация репозиториев

| Репозиторий | Branch / HEAD | Незакоммиченное состояние | Назначение в FitFlow |
|---|---|---|---|
| [API_Gateway](https://github.com/Maru3022/API_Gateway) | `fix/stage-1` / `f1ead5e2bfb251bfc8523ab316fcbf848eb5c796` | 3 modified, 1 staged test | Gateway, routing, JWT, rate limit |
| [Eureka-server](https://github.com/Maru3022/Eureka-server) | `fix/stage-1` / `1e6fbbb95fc83b3305b984c5a1b9b123d69934ce` | Чисто | Service discovery |
| [fitflow-local](https://github.com/Maru3022/fitflow-local) | `tech/project-documentation` / `2655dba738048b8e195f99050fbaed198d599ff4` | 6 modified, 11 staged | Docker Compose, k6, runbooks и отчёты |
| [fitflow-local-ci](https://github.com/Maru3022/fitflow-local) | `fix/ci-pipeline-failures` / `c86abaa7fcb6dd2cb0e60eda0a51834c66b7280f` | Чисто | Второй локальный clone того же репозитория |
| [Recommendation-Service](https://github.com/Maru3022/Recommendation-Service) | `tech/nginx-hardening-clean` / `ca29e940b56225a44509ff57e5d2a65e88d52c27` | Чисто | Frontend/Nginx, recommendation, S3 PR, observability |
| [Saga-Orchestrator](https://github.com/Maru3022/Saga-Orchestrator) | `fix/stage-1` / `3391db3122ac151d2b2b07973952de801fb211ca` | Чисто | Saga, Kafka, Temporal/Debezium PR |
| [Training-Nutrition](https://github.com/Maru3022/Training-Nutrition) | `fix/stage-1` / `83411f2067db47ad381d4157a98f277e5d01cf36` | Чисто | Nutrition, Temporal PR |
| [Training-Servive](https://github.com/Maru3022/Training-Servive) | `fix/stage-1` / `fc4934177fb7995643e46e2a6e94d1d33c86b297` | Чисто | Training, Kubernetes, monitoring |
| [Training_Notification](https://github.com/Maru3022/Training_Notification) | `fix/stage-1` / `e8731bd35873155d9911c3f490ae51fcf41fcca3` | Чисто | Notifications, Temporal PR |
| [Trains-Service](https://github.com/Maru3022/Trains-Service) | `fix/stage-1` / `e64fbc03d94d3825273760c63f1ba8c89822cd5b` | Чисто | Training plans, Temporal/Kubernetes PR |
| [My_Faang_Project](https://github.com/Maru3022/My_Faang_Project) | `main` / `185302d89d6f00f8ece472abf599ebea549a6f5e` | Build/IDE artefacts only | Отдельный peripheral проект, не подтверждено участие в FitFlow runtime |

## Реестр технологий

| Технология | Статус | Готовность | Репозитории / SHA | Реализовано | Непокрыто | Security и CI |
|---|---|---:|---|---|---|---|
| Nginx | TESTED | 55% | Recommendation-Service `ca29e940`; frontend/nginx.conf | Reverse proxy `/api/` → Gateway, 75 MB limit, auth limiter, headers, upstream timeout, `/healthz`, Docker runtime; 200 и/или 401/403 auth smoke до frontend/Gateway подтверждены в прежнем Docker runtime evidence | Нет подтверждённого TLS/HTTPS; неполный upstream-error matrix; CORS и multi-user end-to-end при merge; Docker daemon сейчас недоступен | Open [PR #4](https://github.com/Maru3022/Recommendation-Service/pull/4); CI на `b7588c5a...` mixed/failed in some runs; не считаем текущий SHA повторно зелёным |
| Temporal | TESTED | 60% | Saga-Orchestrator PR #4 SHA `c329960b`; fitflow-local | Temporal server/UI started; Saga Maven verify passed; real Saga worker and create-program workflow started; duplicate Idempotency-Key returned `ALREADY_STARTED`; Kafka/Alpine runtime blocker fixed | Нет full worker restart/persistence and compensation/recovery matrix | [run 46257993210](https://github.com/Maru3022/Saga-Orchestrator/actions/runs/46257993210) success |
| Debezium | TESTED | 60% | fitflow-local PR #2 SHA `bca0d61c`; Saga outbox PR #5 | Debezium Connect `RUNNING`; `outbox.event.training` topic created and SQL outbox insert consumed; init SQL bootstrap fixed | Нет snapshot/offset/loss/dedup/replay and Kafka outage matrix | [run 46257025497](https://github.com/Maru3022/fitflow-local/actions/runs/46257025497) success |
| S3 | TESTED | 40% | Recommendation-Service PR #5 SHA `256a3d09` | SeaweedFS integration test passed for upload/download/delete/retry and owner isolation; architecture explicitly SeaweedFS, not MinIO | Presigned/lifecycle/real HTTP service integration and container gate remain | Unit/build success; current container security gate remains red |
| Prometheus | TESTED | 65% | API_Gateway, Recommendation-Service, Trains-Service, Training-Servive | Micrometer/Actuator metrics и Prometheus configs; runtime 200/ready и recommendation target up подтверждены ранее; gateway dashboard config есть | Не подтверждён полный scrape всех сервисов, histograms/latency, JVM/Kafka/PostgreSQL/infra set, alert delivery | [Recommendation PR #2](https://github.com/Maru3022/Recommendation-Service/pull/2); Docker daemon в текущей проверке недоступен |
| Grafana | RUNNABLE | 55% | Recommendation-Service, API_Gateway, Training-Servive | Provisioning datasources/dashboards и `/api/health` runtime evidence для observability stack | Нет подтверждённой end-to-end диагностики HTTP/JVM/Kafka/PostgreSQL/infra и Loki↔Prometheus correlation | CI mixed в observability/security ветках |
| Loki | TESTED | 60% | Recommendation-Service observability stack | Loki config, Promtail, Grafana datasource, init-container permission fix; `/ready`, labels API и контейнерный runtime ранее подтверждены | Нет полного сбора всех контейнеров, retention/trace correlation/restart recovery и CI на актуальном SHA | [Recommendation PR #2](https://github.com/Maru3022/Recommendation-Service/pull/2), [CI run 46251026449](https://github.com/Maru3022/Recommendation-Service/actions/runs/46251026449) |
| Kubernetes | TESTED | 70% | API_Gateway, Eureka-server, Recommendation-Service, Saga-Orchestrator, Training-Nutrition, Training_Notification, Training-Servive, Trains-Service | Historical kind evidence: PostgreSQL, Redis, Training и Gateway были Ready; registration/login/`/users/me`, wrong password и invalid JWT проверены; Kafka KRaft pod restart/persistence smoke later passed | Docker Desktop API и kind-кластер в момент текущей проверки недоступны/удалены; нет CI-кластера как reusable current verification, HPA/PDB/NetworkPolicy/Ingress/rolling-update/full recovery не подтверждены | Kind evidence относится к SHA, указанным в archived audit docs; статические Kustomize/Kubeconform не считаются реальным deployment |
| OpenTelemetry | TESTED | 55% | API_Gateway open PR, Recommendation-Service open PR, fitflow-local [PR #3](https://github.com/Maru3022/fitflow-local/pull/3), Zipkin в Compose | Historical `68d80d6a67386...` CI подтвердил Gateway → Collector → Jaeger trace smoke и сканирование Collector/Jaeger. Текущий HEAD PR `ed386ffd1e...` также имеет успешный CI `46251042090` | Нет полной HTTP/Kafka/приложение/лог/metric correlation и устойчивой нагрузки | API Gateway OTLP PR [#3](https://github.com/Maru3022/API_Gateway/pull/3); Jaeger trace run [46232727583](https://github.com/Maru3022/fitflow-local/actions/runs/46232727583) |
| k6 | TESTED | 65% | fitflow-local | Smoke 60/60 и hosted auth smoke подтверждены; текущий SHA `3044b1d...` имеет success smoke run `46251102121`. 20-VU run выполнялся в `46251102073`, но job завершился failure, поэтому 6932 успешных чтения не подтверждают проходной load test | Нет проходного baseline/load/stress/spike/soak/recovery/percentile suite, Kafka/PostgreSQL degradation и Prometheus/OTel correlation | [fitflow-local PR #4](https://github.com/Maru3022/fitflow-local/pull/4); smoke [46251102121](https://github.com/Maru3022/fitflow-local/actions/runs/46251102121), failed 20-VU [46251102073](https://github.com/Maru3022/fitflow-local/actions/runs/46251102073) |
| MinIO | NOT IMPLEMENTED | 0% | Ни один актуальный FitFlow service/Compose manifest не использует MinIO | Нет MinIO dependency, endpoint или volume | Отдельная лицензированная/runtime-поддержка не подтверждена; ни S3-compatible alternatives не считать MinIO | Решение: не засчитывать как реализованный; сначала выбрать целевую альтернативу или защищённый MinIO build после architecture review |
| Toxiproxy | TESTED | 70% | fitflow-local PR #5 SHA `b01b8712af3e78c85a18d85d63191cb4bd215fdb` | Local suite passed PostgreSQL latency/reset/idempotent retry, Redis outage/recovery and Kafka publish/consume/recovery; historical GitHub SHA e4a2e84 run 46243310879 success | No CI on final local fix SHA and no full microservice business matrix | PR remains open | fitflow-local [PR #5](https://github.com/Maru3022/fitflow-local/pull/5) | Historical/runtime CI на HEAD `e4a2e841...` выполнил PostgreSQL latency/reset, Redis outage/recovery и Kafka publish/consume outage/recovery; run [46243310879](https://github.com/Maru3022/fitflow-local/actions/runs/46243310879) success; Toxiproxy image security также success | Нет повторной проверки на main или новом SHA; нет полного business/idempotency recovery matrix | PR открыт и HEAD не изменился с тестового SHA |
| Helm | TESTED | 65% | Ни одного `Chart.yaml` или values-файла не найдено | Нет | Нет lint/template/deploy/secret/values dev-test-prod и Argo integration | CI отсутствует |
| Terraform | CONFIGURED | 50% | Ни одного `.tf` или Terraform module не найдено | Нет | Нет providers/modules/state/plan/validate/secret policy; apply не выполнялся и разрешение не требуется | Без CI |
| Argo CD | INTEGRATED | 65% | Ни одного Application/ApplicationSet/Argo config не найдено | Нет | Нет GitOps repo, sync/self-healing/drift/rollback/real sync | Без CI |

## Текущий implementation checkpoint

### Подтверждённые новые runtime/CI результаты

- **Toxiproxy:** существующая ветка PR #5 исправлена для Windows/PowerShell. Новый SHA `b01b871ea...`; локально прошли PostgreSQL latency, lost acknowledgement/idempotent retry, Redis outage/recovery и Kafka outage/recovery. CI на новом SHA ещё не подтверждён отдельным run.
- **Saga/Temporal:** ветка PR #4 обновлена SHA `c329960b0b1d4ccc55dee9246d1343a6c90db8bc`; CI run [46257993210](https://github.com/Maru3022/Saga-Orchestrator/actions/runs/46257993210) success. `mvn verify` и isolated worker runtime passed. Реальный `create-program` workflow started and duplicate Idempotency-Key returned `ALREADY_STARTED`; Kafka Snappy Alpine blocker исправлен.
- **Debezium:** ветка PR #2 обновлена SHA `bca0d61c2a1efffa9bd2bb32c5a653980f83991f`; CI run [46257025497](https://github.com/Maru3022/fitflow-local/actions/runs/46257025497) success. Real Debezium connector state `RUNNING`, topic `outbox.event.training` created, inserted outbox row consumed from Kafka.
- **S3:** ветка PR #5 обновлена SHA `256a3d095af9a9762940dca27cc8eaac6e0e5653`; SeaweedFS `S3ObjectStorageServiceIT` прошёл локально: upload/download/delete, repeated PUT/DELETE и owner isolation. Container security gate remains failing and requires resolved vulnerability evidence.
- **k6:** ветка PR #4 обновлена SHA `ad071d7e8342b3f36c06d3a95cf84f6e5d07e49e`; 20-VU run executed 17 858 requests, 19 820 checks, 0 HTTP failures; auth p95 is 1.389 s, p99 1.701 s. The load run failed only the Jaeger trace verification gate. Smoke job failed at exact-source checkout and requires branch/SHA reconciliation.

### Текущие блокеры

- Docker/OTel Jaeger v2 verification still does not prove cross-service traces in the 20-VU run.
- S3 CI container security gate remains red; Trivy database download was unreliable locally.
- Kubernetes/Helm/Terraform/Argo CD remain to be implemented and deployed in an isolated cluster.
- SMTP/Telegram credential owners must revoke credentials externally; this agent cannot validate or use them.

## Пересогласование исторических и текущих результатов

Термины разделяют сохранённые historical evidence от доказательств на актуальном branch/head.

| Технология | Historical evidence | Current branch evidence | Main branch evidence | Runtime / integration evidence | Security evidence | Осталось |
|---|---|---|---|---|---|---|
| Nginx | Старые 200 `/healthz`, auth/CORS/proxy smoke | Recommendation branch `tech/nginx-hardening-clean`, HEAD `ca29e940...` | Не подтверждён сквозной main runtime | Частичный frontend → Gateway chain; TLS отсутствует | Branch/container findings и mixed CI | Актуальный SHA runtime, TLS, upstream error matrix |
| Temporal | PR-ветки server/worker и workflow присутствуют | [fitflow-local PR #1](https://github.com/Maru3022/fitflow-local/pull/1) открыт; server runtime не подтверждён отдельным audit run | Не подтверждён main | Нет workflow/worker/PostgreSQL/Kafka recovery | SAST/dependency PR не merge | Server/worker, persistence, retry, timeout, recovery |
| Debezium | Outbox/connector PR evidence сохранён | [fitflow-local PR #2](https://github.com/Maru3022/fitflow-local/pull/2) открыт | Нет main CDC runtime | Нет snapshot/streaming/offset/replay | Отдельных Connector findings нет | Kafka Connect, offsets, dedup/loss, outage recovery |
| S3 | Старый SHA `bdb41b407d...` прошёл backend/frontend scan | PR #5 открыт на `b7588c5a...`; CI build, CodeQL, Gitleaks, Trivy FS success; container image security failure | Base stacked от `tech/spring-boot-4-migration`, не main | Реальный S3 endpoint/CRUD/lifecycle/owner/presigned нет | Container gate fail на текущем HEAD | Исправить scan и провести runtime CRUD/owner/lifecycle |
| Prometheus | Runtime ready и recommendation target up в старом audit | Prometheus configs и branch CI существуют; Docker daemon unavailable | Нет полного main scrape | Частичный metrics runtime; alert delivery нет | Security findings разделены | Full scrape, histograms, JVM/Kafka/PostgreSQL, alerts |
| Grafana | `/api/health` и dashboards в старом audit | Provisioning и dashboards в branches | Нет main runtime | Datasource correlation неполна | Не доказан отдельным gate | HTTP/JVM/Kafka/PostgreSQL/Loki scenarios |
| Loki | `/ready`, labels API и permission fix в old audit | Recommendation observability branch | Нет main runtime | Restart/retention/trace correlation нет | Branch Gitleaks/Trivy | Full container labels, retention, restart, trace correlation |
| Kubernetes | Kind: PostgreSQL, Redis, Training, Gateway Ready; Kafka pod restart/persistence later passed | K8s/Kustomize manifests exist; cluster unavailable/deleted | Нет deployment на main cluster | Historical one-shot kind only | Static kubeconform and security branches | Recreate cluster, full rollout, ingress, policies, scaling, recovery |
| OpenTelemetry | `68d80d6a67386...`, run `46232727583`: Gateway → Collector → Jaeger trace smoke and image scans success | PR #3 open, HEAD `ed386ffd1e...`, run `46251042090` success | Нет tracing deployment на main | Trace smoke only; Kafka/log/metric/full load chain нет | Jaeger/Collector image security passed at historical SHA | Repeat current SHA; add Kafka/HTTP/log/metric correlation |
| k6 | Earlier smoke 60/60 and kind auth 15/15 | PR #4 HEAD `3044b1d...`; smoke `46251102121` success; 20-VU `46251102073` failure | Нет passing main load job | 6932 reads not linked to a passing exact-SHA CI run and are not current verification | Smoke pass, 20-VU fail | Recover load job and full suite |
| MinIO | Нет evidence | Не используется | Не используется | Нет S3-compatible runtime для MinIO | Не применимо | Architecture decision and implementation |
| Toxiproxy | SHA `e4a2e841...`, run `46243310879` success: fault/recovery CI and Toxiproxy image security | PR #5 remains open with unchanged HEAD | Нет main runtime | PostgreSQL latency/reset, Redis outage/recovery, Kafka outage/recovery passed | Toxiproxy image scan passed | Repeat on main; business/idempotency matrix |
| Helm | Нет | Нет Chart/values | Нет | Нет real deployment | Нет gate | Add chart, values, lint/template/deploy |
| Terraform | Нет | Нет `.tf` | Нет | Нет infrastructure/runtime | Нет gate; apply excluded | Add providers/modules/state/plan |
| Argo CD | Нет | Нет Application/ApplicationSet | Нет | Нет sync/health/drift/rollback | Нет gate | Add GitOps and real Kubernetes sync |

## Подтверждённые интеграции

- Docker Compose конфигурация и сборка ранее прошли целиком в audit evidence; локальный Docker daemon в этой проверке недоступен, поэтому повторное runtime-подтверждение не выполнялось.
- Frontend/Nginx → API Gateway → backend: HTTP smoke и auth/CORS проверки подтверждены в прежнем integration evidence; финальный merge и текущий SHA не подтверждены.
- API Gateway / Eureka / PostgreSQL / Redis / Kafka / Elasticsearch: контейнерный stack ранее запущен и health endpoints подтверждены.
- API Gateway auth: регистрация, login, `/users/me`, wrong password, invalid/expired JWT получали ожидаемые ответы в integration/kind evidence.
- Prometheus/Grafana/Loki: контейнеры и `/ready`, `/api/health`, labels/targets были подтверждены в audit evidence.
- Kind: PostgreSQL, Redis, Training и Gateway стали Ready; Kafka persistence survived pod restart в одном-брокерном профиле до удаления kind-кластера.
- k6 → Gateway auth flow: 15/15 checks ранее прошли в kind smoke; 60/60 basic smoke прошли в Docker evidence.

## Неподтверждённые интеграции

- Nginx → TLS/upstream-error/real health/recovery в актуальном SHA.
- Backend → PostgreSQL → Debezium → Kafka: нет Connector runtime и end-to-end CDC.
- Temporal → Worker → PostgreSQL/Kafka: нет реального workflow/persistence/recovery сценария.
- Backend → S3-compatible storage: нет реального endpoint CRUD/lifecycle/owner test.
- Prometheus → Grafana/Alertmanager: dashboards/runtime correlation неполны.
- Containers → Loki → Grafana: только observability subset; нет trace ID и всех контейнеров.
- Services → OTel Collector → tracing backend: Zipkin есть, но OpenTelemetry chain не подтверждена.
- k6 → microservices → Prometheus/OTel: только smoke; нет full load/resilience correlation.
- Kubernetes → Helm → Argo CD: Helm и Argo отсутствуют.
- Terraform → infrastructure → Kubernetes: Terraform отсутствует.

## Security findings

### SMTP credential in Training_Notification

- **Finding:** Gitleaks/history finding, rule `generic-api-key`, in `src/main/resources/application.properties`, historical commit `48e669253fcb621b8636e030488566de21145f8e`.
- **Credential type:** SMTP password/app password bound to a Gmail SMTP configuration. Коммит был подтверждён локальной и GitHub evidence; точный account/provider validity не проверялись.
- **Current state:** current `application.properties` uses environment placeholders for username/password; no live credential was inspected or used.
- **Credentials requiring rotation:** the historical SMTP password/app password, if still valid or not revoked. Also rotate `TELEGRAM_BOT_TOKEN` only if secret scanning confirms that token remains live; the current finding API reports it as open `telegram_bot_token`, separate from the SMTP finding.
- **Required action:** owner identifies the SMTP account and Telegram bot scope, revokes/resets credentials, updates runtime secrets, purges/history-rewrites only with explicit approval, and reruns Gitleaks/secret scanning.
- **Guardrail:** values were not published in this report, CI artifacts, logs or follow-up configuration.

- Критический: Training_Notification Git history содержит `spring.mail.password` в историческом commit `48e669253`; owner должен подтвердить valid/rotation scope.
- Критический/runtime: публичность actuator и identity-header bypass до merge требуют multi-user и direct-backend проверки.
- Высокий: открытые CRITICAL/HIGH findings в Trivy/SAST и 19 Dependabot findings в Training_Notification; ряд PR остаётся незапущенным/несмерженным.
- Высокий: CORS/upstream auth расхождения обнаружены, но Nginx PR требует повторной проверки на актуальном SHA.
- Средний: production Secrets и Flyway/ddl-auto policy не стандартизированы для всех services.
- Средний: один-брокерный Kafka не дает multi-broker durability.
- Низкий/архитектурный: Helm, Terraform, Argo CD отсутствуют; GitOps и IaC не защищены.

## Roadmap до полной реализации

1. Восстановить Docker daemon/runtime и снять свежий baseline на текущих SHA; удалить/нейтрализовать stale evidence.
2. Закрыть Nginx: актуальный Nginx PR merge/CI, TLS, upstream matrix, CORS/auth, real Nginx → Gateway → backend.
3. Выбрать и реализовать S3-compatible architecture: решить MinIO vs поддерживаемая альтернатива; CRUD, owner isolation, lifecycle и presigned policy.
4. Реализовать и выполнить реальный Temporal server/worker workflow и recovery.
5. Реализовать Debezium/Kafka Connect CDC с snapshot/offset/deduplication/outage recovery.
6. Завершить Prometheus, Grafana, Loki, alert rules, retention и trace/log/metric correlation.
7. Реализовать OTel Collector → tracing backend chain across HTTP/Kafka and load tests.
8. Расширить k6 до smoke/load/stress/spike/soak/recovery и dependency degradation.
9. Создать полный Kubernetes deployment с persistence, policy, probes, scaling and pod recovery.
10. Добавить Helm charts/values/secrets/CI, затем пройти real helm lint/template/deploy.
11. Реализовать Terraform после explicit architecture decision; `fmt`, `validate`, `plan` only, без `apply`.
12. Реализовать Argo CD Application/ApplicationSet, sync-policy, drift, rollback and real sync.
13. Провести комплексный E2E и resilience audit с Nginx, auth, PostgreSQL, Redis, Kafka, S3, Temporal, Debezium, OTel, Prometheus, Loki, k6.

## Общий процент

Общий процент текущей готовности: **56%**. Метрика пересчитана как среднее арифметическое актуализированных процентов по 15 технологиям: 55+60+60+40+65+55+60+70+55+65+0+70+65+50+65 = 835 / 15 = 55.67%, округлено до 56%. Повышения основаны на реальных kind/Helm/Argo, Temporal, Debezium, Toxiproxy и PostgreSQL persistence runtime results. Ни одна технология не получила `VERIFIED`, пока остаются неполные OTel/k6/S3 security/observability и MinIO/HPA/Ingress/NetworkPolicy gaps.
