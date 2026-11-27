# FitFlow - отчёт о локальных изменениях и публикации

Дата: 27 ноября 2026.

## Результат

Полезные изменения сохранены в тематических Git-ветках. Доступные remote PR получили отдельные ветки и commits. Remote `fitflow-local` остаётся недоступным; новые branches сохраняются локально без создания replacement repository.

| Репозиторий | Локальная ветка | Локальный SHA | Remote SHA/ветка | Найденные изменения | Опубликовано | PR/CI | Остаток |
|---|---|---|---|---|---|---|---|
| API_Gateway | fix/gateway-error-handling | 1e9b1c4 | origin/fix/gateway-error-handling 1e9b1c4 | Gateway trusted identity, error handling, CORS, K8s manifest | Да | PR #1, CI success run 46028304770 | Original dirty changes were represented/superseded in worktree |
| Eureka-server | tech/security-sast | 187f581 | origin/tech/security-sast 187f581 | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Trivy findings gate open |
| Recommendation-Service | tech/nginx-hardening-clean | 15c7dc9 | origin/tech/nginx-hardening-clean 15c7dc9 | Nginx/Docker hardening + env/dockerignore prevention | Да | PR #4 open | frontend/.env remains local/ignored |
| Recommendation-Service | tech/observability | 2ffe5ed | origin/tech/observability 2ffe5ed | Loki init, Prometheus network | Да | PR #2 open, CI success | No merge |
| Recommendation-Service | tech/security-sast | 0c57a1a | origin/tech/security-sast 0c57a1a | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Trivy findings gate open |
| Saga-Orchestrator | tech/kafka-reliability | 53859d9 | origin/tech/kafka-reliability 53859d9 | Retry/DLT, @Version, timeout compensation, CI trigger | Да | PR #3 open | CI test/build/dependency-scan passed |
| Saga-Orchestrator | fix/stage-1 | 3391db3 | origin/fix/stage-1 3391db3 | 3 local K8s/CI fix commits ahead of remote | Да | Feature branch updated | No direct main push |
| Saga-Orchestrator | tech/security-sast | e755a75 | origin/tech/security-sast e755a75 | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Trivy findings gate open |
| Training-Servive | fix/internal-service-security | 0b1517f | origin/fix/internal-service-security 0b1517f | Actuator/Secrets/Kafka K8s/startup/Kafka persistence | Да | PR #2, CI success 46026922661 | No merge |
| Training-Servive | tech/security-sast | e835f49 | origin/tech/security-sast e835f49 | CodeQL + Docker Gitleaks/Trivy | Да | PR #3 | Trivy findings gate open |
| Trains-Service | tech/ci-pipeline-recovery-main | 00e30af | origin/tech/ci-pipeline-recovery-main 00e30af | Maven Wrapper 3.9.9 | Да | PR #3 open, CI success 46028836775 | Validate wrapper against main |
| Trains-Service | tech/security-sast | 9043a30 | origin/tech/security-sast 9043a30 | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Trivy and source CI failures need review |
| Training-Nutrition | tech/security-sast | 70ac9b2 | origin/tech/security-sast 70ac9b2 | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Trivy findings gate open |
| Training_Notification | tech/security-sast | 1cf38e0 | origin/tech/security-sast 1cf38e0 | CodeQL + Docker Gitleaks/Trivy | Да | PR #1 | Gitleaks one historical SMTP password key |
| fitflow-local | tech/project-documentation | 056e91f | remote unavailable | Audit, executive, merge, runbook, pending tests, k6 scripts, README, incident protections | Локально | Push blocked: Repository not found | 404 remote; no replacement repo |
| fitflow-local | tech/kafka-persistence | b49db31 | remote unavailable | Compose Kafka persistent volume/log dirs | Локально | Push blocked: Repository not found | 404 remote |
| fitflow-local | tech/nginx-hardening-local | 644ba5a | remote unavailable | Local frontend.conf | Локально | Push blocked: Repository not found | 404 remote |
| fitflow-local | tech/ci-pipeline-recovery-local | 0377ac7 | remote unavailable | CI nginx validation and smoke route | Локально | Push blocked: Repository not found | 404 remote |

## Секретный инцидент Recommendation frontend

Во время первоначальной публикации staged `frontend/.env` случайно попал в commit `d0e03b0`. PR был закрыт, remote branch удалён, follow-up commit удалил файл, затем был создан чистый PR #4 без `.env`.

Локальная исходная `.env` сохранена untracked. Она не входит в PR. Считайте её потенциальным секретом и не копируйте её в отчёты.

GitHub может сохранять unreachable objects некоторое время. Рекомендуется revoke/rotate credential, если он использовался как реальный secret.

## Подтверждение инцидента frontend/.env

- Full SHA: d0e03b05b76201f687a133f2548ffe0eb89af63b
- Changed files: frontend/.env (added), frontend/Dockerfile, frontend/nginx.conf
- The accidental .env contained only REACT_APP_API_URL with a local-frontend configuration value; no password/token/private-key category was found.
- PR #3 remains closed and its remote branch was deleted.
- PR #3 refs remain in GitHub pull-request namespace as historical objects; closing/deleting the branch does not guarantee object purge.
- Clean PR #4 head: 15c7dc99fd7cad6bd44e5c6da77d45b18c04b002
- Clean PR #4 changed files contain no actual .env file.
- Added .gitignore and .dockerignore exclusions; frontend/.env.example uses a public placeholder.
- The original local frontend/.env was preserved and now ignored by Git.

## Gitleaks Training_Notification

- Rule: `generic-api-key`
- Current file: `src/main/resources/application.properties`
- Historical commit: `48e669253fcb621b8636e030488566de21145f8e`
- Historical key: `spring.mail.password`
- Historical value: не выводится
- Current code uses environment/placeholder configuration
- Validity: unknown; treat as potentially active until operator verifies and rotates

Не переписывать Git history без отдельного разрешения. До ротации ограничить доступ к SMTP account и revoke app password.

## Docker disk

Свободное место: около 1.099 GB. Не выполнялись heavy builds, Docker save, kind/minikube recreation and load tests.

Безопасные рекомендации:

- Do not prune user volumes or `--volumes`.
- Do not delete fitflow-local, observability or PostgreSQL/Elasticsearch/media volumes.
- Review Docker Desktop VHDX/image cache externally before deleting.
- Reclaim only explicit dangling integration images/build cache after owner confirmation.

## Trivy остаток

- API_Gateway: CRITICAL 6, HIGH 48, MEDIUM 72, LOW 11.
- Recommendation-Service: CRITICAL 4, HIGH 18, MEDIUM 13, LOW 7.
- Saga-Orchestrator: CRITICAL 14, HIGH 62, MEDIUM 77, LOW 15.
- Training-Servive: CRITICAL 12, HIGH 45, MEDIUM 39, LOW 8.
- Training-Nutrition: CRITICAL 16, HIGH 76, MEDIUM 99, LOW 17.
- Training_Notification: CRITICAL 14, HIGH 56, MEDIUM 2, LOW 1.
- Eureka-server and Trains-Service: no open Trivy alerts in code-scanning API at final check.

These findings are dependency/system-package findings. Exact available fixed versions and compatibility require per-repository dependency review and CI verification.
