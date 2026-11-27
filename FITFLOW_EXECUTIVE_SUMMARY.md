# FitFlow - executive summary

## Результат

FitFlow продвинулся от статического аудита к реальной local-runtime проверке. Docker Compose stack собран и запущен, основные health endpoints и k6 smoke подтверждены. Параллельно усилены DevSecOps контроли и исправлены Kafka/Saga и Loki ошибки.

Это не production-ready release: Kubernetes недоступен, несколько critical/high audit findings остаются без merge или runtime proof, а login/CORS расхождения выявлены реальными HTTP checks.

## Что реально сделано

1. Gitleaks и Trivy jobs добавлены в существующие open CodeQL PR восьми сервисов.
2. Фактический CodeQL/Dependabot inventory сформирован; open findings не скрыты.
3. Training-Servive main alert остаётся open до merge PR #2, который уже ограничивает Actuator.
4. Saga listeners переведены на retry/DLT, добавлен @Version и timeout compensation; локальный Maven verify 27/27 passed.
5. Loki permission blocker исправлен init-container, Prometheus и Loki runtime проверены.
6. Полный Docker Compose build/up прошёл.
7. k6 smoke прошёл: 60/60 checks, p95 29.78 ms.

## Критические оставшиеся риски

- API Gateway `/actuator/prometheus` в собранном main образе ещё открыт.
- `/api/v1/auth/login` через frontend proxy возвращает 500.
- CORS preflight через frontend не подтвердил Allow-Origin/Allow-Methods.
- BOLA PRIVATE/FOLLOWERS и identity-header bypass требуют real multi-user runtime tests.
- Kafka rebalance/DLT и PostgreSQL/Saga partial failures не пройдены в реальном отказоустойчивом сценарии.
- Kubernetes cluster недоступен.
- node-exporter Prometheus target не был ready в runtime subset.
- 19 Dependabot findings остаются открытыми в Training_Notification; 1 high в Saga.

## Открытые ключевые PR

- API Gateway: PR #1 исправления Gateway и #2 CodeQL/DevSecOps.
- Training-Servive: PR #2 security, #3 CodeQL/DevSecOps.
- Saga-Orchestrator: PR #2 Dependabot, PR #3 Kafka reliability, PR #1 CodeQL/DevSecOps.
- Recommendation-Service: PR #2 observability, PR #1 CodeQL/DevSecOps.
- Training_Notification: PR #2–#5 dependency fixes и PR #1 CodeQL/DevSecOps.
- Остальные service CodeQL/DevSecOps PR остаются open.

## Рекомендуемый порядок merge

1. Training-Servive security PR #2.
2. API Gateway PR #1.
3. Saga PR #3 и PostgreSQL dependabot PR #2 после CI.
4. Training_Notification dependency PR #2–#5.
5. Recommendation observability PR #2.
6. Остальные CodeQL/DevSecOps PR.
7. Kubernetes и observability follow-up только после runtime CORS/login fixes и Secret review.

Не выполнять автоматический merge. Не менять branch protection до отдельного одобрения.

## Актуальное интеграционное состояние

- API Gateway SHA `438528d668eaa66cc030a989680846a0c2d50dc6` прошёл integration CORS/auth runtime checks.
- Registration/login/protected `/users/me`: success.
- Wrong password, invalid JWT и expired JWT: `401`.
- Allowed integration origin `127.0.0.1:5174`: preflight `200`; untrusted origin: `403`.
- Kind cluster `fitflow-integration` successfully deployed PostgreSQL, Redis, Training and Gateway.
- Kind registration/login/me: `200/200/200`.
- Kind k6 authenticated smoke: 15/15 checks, p95 1495 ms, 0 HTTP failures.
- Kafka image loading to kind is blocked by local kind/containerd digest import error.
- Docker Desktop Kubernetes remains unavailable; kind is the confirmed alternative runtime.

## Обновление к 27 ноября 2026

- Kind-кластер был удалён при целевой очистке disk; Docker Desktop cluster остаётся нетронутым.
- Основной Compose stack и observability stack сохранены.
- Kafka persistence defect found and fixed in project manifests.
- Kafka KRaft persisted record survived pod restart in kind.
- Gateway PR head: `cc1714212f1013dfd80645340c3858543d052d22`, CI in progress.
- Training PR head: `0b1517fd2b01fc1f61d532184073ba2f379ada4e`, CI in progress.
- Security direct Docker gates pushed to all existing SAST PR branches.
- No exact-SHA GitHub runs were yet observable for the final security SHAs.
- Full kind redeployment and multi-broker Kafka tests are blocked until kind cluster is recreated and sufficient disk is available.

## Актуальный GitHub/CI status

- API Gateway PR #1 exact head `1e9b1c4331d725dd1a4a169893a00887a505d088`: CI passed.
- Training PR #2 exact head `0b1517fd2b01fc1f61d532184073ba2f379ada4e`: CI passed.
- Trains CI PR #3 exact head `00e30af664d9b854c4bad5d8e832fbf775f21bb5`: CI passed.
- Saga PR #3 retargeted to main and trigger fixed; exact run `46029276411` passed test/build/dependency-scan, deploy/docker skipped.
- Recommendation PR #2 exact CI passed.
- Direct Docker Trivy confirmed findings and uploaded SARIF.
- Training_Notification Gitleaks confirmed one Git-history leak; remediation report is pending.
  Historical key: `spring.mail.password`, commit `48e669253fcb621b8636e030488566de21145f8e`. Validity and SMTP account scope require operator verification and app-password rotation.
