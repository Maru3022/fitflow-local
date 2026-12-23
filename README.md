<div align="center">

# 🏋️ FitFlow Local Runtime

**Compose-окружение, интеграционные проверки и локальный запуск FitFlow**

[![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker)](https://docs.docker.com/compose/)
[![CI](https://github.com/Maru3022/fitflow-local/actions/workflows/ci.yml/badge.svg?branch=security%2Fscan-first-party-images)](https://github.com/Maru3022/fitflow-local/actions/workflows/ci.yml)
[![Security](https://github.com/Maru3022/fitflow-local/actions/workflows/security.yml/badge.svg?branch=security%2Fscan-first-party-images)](https://github.com/Maru3022/fitflow-local/actions/workflows/security.yml)

[FitFlow architecture](https://github.com/Maru3022/project-hub) · [Runtime manifest](runtime-manifest.json) · [Security guide](SECURITY.md) · [Открытый PR](https://github.com/Maru3022/fitflow-local/pull/16)

</div>

---

## Навигация

- [Что это за репозиторий](#-что-это-за-репозиторий)
- [Что входит в окружение](#-что-входит-в-окружение)
- [Быстрый старт на Windows](#-быстрый-старт-на-windows)
- [Проверка интеграционного сценария](#-проверка-интеграционного-сценария)
- [Compose и CI](#-compose-и-ci)
- [Переменные окружения](#-переменные-окружения)
- [Диагностика](#-диагностика)
- [Безопасность и ограничения](#-безопасность-и-ограничения)

## 🎯 Что это за репозиторий

Это **integration/runtime repository** платформы FitFlow, а не ещё один бизнес-микросервис. Здесь собраны Docker Compose-конфигурации, локальные настройки, стартовые скрипты, smoke tests и manifest с закреплёнными версиями/коммитами приложений.

Репозиторий нужен, чтобы поднимать сервисы вместе и проверять межсервисные сценарии в воспроизводимом окружении.

## 🧱 Что входит в окружение

В <strong>compose.yaml</strong> описан локальный runtime. Состав приложений и закреплённые source revisions отражены в **[runtime-manifest.json](runtime-manifest.json)**.

| Слой | Компоненты |
|---|---|
| Edge | Frontend / Nginx, API Gateway |
| Discovery | Eureka Server |
| Бизнес-сервисы | Training, Trains, Nutrition, Notification, Saga Orchestrator |
| Messaging | Apache Kafka |
| Persistence | PostgreSQL |
| Cache | Redis |
| Search | Elasticsearch |
| Observability | OpenTelemetry Collector, Jaeger, Prometheus, Grafana, Loki, Promtail |
| Email testing | Mailpit |

В manifest закрепляются не только названия репозиториев, но и ветки/commit SHA. Это позволяет понимать, какие именно версии приложений использовались в проверке, вместо сборки с плавающего main.

~~~mermaid
flowchart TB
    Browser[Browser] --> Frontend[Frontend / Nginx]
    Frontend --> Gateway[API Gateway]
    Gateway --> Eureka[Eureka]
    Gateway --> Services[FitFlow application services]
    Services --> PG[(PostgreSQL)]
    Services --> Redis[(Redis)]
    Services --> Kafka[(Kafka)]
    Services --> ES[(Elasticsearch)]
    Services --> OTel[OpenTelemetry]
    OTel --> Jaeger[Jaeger]
    OTel --> Prometheus[Prometheus]
    Services --> Loki[Loki / Promtail]
    Notification[Notification Service] --> Mailpit[Mailpit]
~~~

## 🚀 Быстрый старт на Windows

**Требования:** Windows PowerShell, Docker Desktop с запущенным Docker Engine и свободные ресурсы для сборки и старта нескольких контейнеров.

1. Клонируйте репозиторий:

   ~~~powershell
   git clone https://github.com/Maru3022/fitflow-local.git
   cd fitflow-local
   ~~~

2. Запустите стартовый скрипт:

   ~~~powershell
   .\start.ps1
   ~~~

3. Скрипт создаст **.env**, если файла ещё нет, сгенерирует локальные значения JWT_SECRET и INTERNAL_GATEWAY_SECRET, запустит Compose и дождётся health-check Gateway и HTTP-ответа frontend.

После успешного старта:

| Компонент | Локальный адрес |
|---|---|
| Frontend | **http://localhost:5173** |
| API Gateway health | **http://localhost:8075/actuator/health** |
| Mailpit | **http://localhost:8025** |
| Tracing UI | **http://localhost:9411** |

Порт frontend можно изменить через APP_PORT в локальном .env. Скрипт ограничивает параллелизм Compose до двух сборок по умолчанию, чтобы снизить пиковую нагрузку на Docker Desktop.

## ✅ Проверка интеграционного сценария

После того как start.ps1 завершился успешно:

~~~powershell
.\smoke-test.ps1
~~~

Smoke test последовательно проверяет семь пользовательских этапов:

1. Регистрация пользователя и получение access token.
2. Чтение собственного профиля и сверка идентификатора пользователя с JWT.
3. Создание тренировочной записи.
4. Доступ к nutrition advice и tips.
5. Создание приёма пищи и проверка сохранения.
6. Создание community post.
7. Получение персональной ленты.

Скрипт проверяет взаимодействие через публичную точку входа Gateway; это полезнее, чем проверять только то, что контейнеры находятся в состоянии <strong>running</strong>.

Остановить окружение:

~~~powershell
.\stop.ps1
~~~

## 🧪 Compose и CI

| Файл | Назначение |
|---|---|
| **compose.yaml** | Основной локальный runtime |
| **compose.smoke.yaml** | Изолированный smoke overlay с отдельными именами проекта, network и volumes |
| **compose.eureka-e2e.yaml** | Изолированный runtime для Eureka registration, Gateway routing и recovery сценариев |
| **runtime-manifest.json** | Pinned branches/SHAs и версии сервисов для воспроизводимых сборок |
| **.env.example** | Локальные настройки разработчика |
| **.env.smoke.example** | Шаблон отдельного окружения smoke tests |

GitHub Actions в текущей ветке:

- **CI** — сборка, проверки сервисов, dependency convergence и isolated Eureka/observability E2E.
- **Security** — full-history secret scan и инфраструктурный/dependency scan.
- Отдельный [Full Compose smoke workflow run](https://github.com/Maru3022/fitflow-local/actions/runs/51400627182) подтверждает успешный smoke полного Compose на отдельной интеграционной ветке.

Последние проверенные запуски этой ветки:
- [CI run #51410480785](https://github.com/Maru3022/fitflow-local/actions/runs/51410480785)
- [Security run #51410480790](https://github.com/Maru3022/fitflow-local/actions/runs/51410480790)

Статус workflow зависит от ветки и commit SHA. Исторические красные/отменённые запуски не означают, что актуальный запуск на текущем коммите тоже провален.

## ⚙️ Переменные окружения

Для обычной локальной разработки используется **.env.example**. Стартовый скрипт создаёт .env автоматически, если его нет. Не нужно копировать секреты из чужой среды.

Для изолированного smoke runtime используется отдельный шаблон **.env.smoke.example**. В нём перечислены:
- уникальные имена Compose project и network;
- пути к закреплённым checkout-каталогам сервисов;
- путь к общему Dockerfile;
- отдельные случайные значения JWT, internal gateway, PostgreSQL и Grafana secrets.

<details>
<summary><strong>Настройка отдельного smoke runtime</strong></summary>

~~~powershell
Copy-Item .env.smoke.example .env.smoke
~~~

Далее задайте все обязательные пути и сгенерируйте независимые секреты. Не используйте local development credentials как production secrets и не коммитьте .env.smoke.

Назначение каждой переменной описано в **runtime-manifest.json**. Пути должны указывать на точные checkout revisions, соответствующие manifest.

</details>

## 🛠️ Диагностика

| Симптом | Что проверить |
|---|---|
| Docker Engine недоступен | Запущен ли Docker Desktop; выполните команду <strong>docker info</strong> |
| Compose не может собрать image | Build context и пути из runtime manifest |
| Gateway не healthy | Логи Eureka и Gateway, регистрацию downstream-сервисов |
| Frontend не отвечает | APP_BIND_ADDRESS, APP_PORT, Nginx container logs |
| Smoke test получает 401/403 | Access token, JWT secret и запрос через Gateway |
| Сборка упирается в ресурсы | Используйте последовательную/ограниченную сборку; не запускайте несколько холодных image builds параллельно |

Полезные команды:

~~~powershell
docker compose -f compose.yaml ps
docker compose -f compose.yaml logs --tail 200
docker compose -f compose.yaml config
~~~

Для безопасной остановки используйте stop.ps1. Перед очисткой volumes убедитесь, что в них нет нужных локальных данных.

## 🔐 Безопасность и ограничения

- .env, .env.smoke и любые реальные секреты не должны попадать в Git.
- Локальные значения в шаблонах не предназначены для production.
- Smoke runtime использует отдельные имена проектов, сети и volumes, чтобы не пересекаться с чужими Compose-окружениями.
- Не запускайте разрушительные команды очистки Docker volumes, если не проверили их владельца и содержимое.
- CI E2E доказывает только проверенные сценарии. Он не является доказательством полного production readiness, внешней доступности, TLS/DNS или работы всех возможных бизнес-процессов.

## 🔗 Репозитории компонентов

- [Central architecture & documentation](https://github.com/Maru3022/project-hub)
- [API Gateway](https://github.com/Maru3022/API_Gateway)
- [Eureka Server](https://github.com/Maru3022/Eureka-server)
- [Training Service](https://github.com/Maru3022/Training-Servive)
- [Trains Service](https://github.com/Maru3022/Trains-Service)
- [Nutrition Service](https://github.com/Maru3022/Training-Nutrition)
- [Notification Service](https://github.com/Maru3022/Training_Notification)
- [Saga Orchestrator](https://github.com/Maru3022/Saga-Orchestrator)
- [Recommendation Service](https://github.com/Maru3022/Recommendation-Service)

---

<div align="center">

**FitFlow Local Runtime**  
Compose · Integration E2E · Security Scanning · Reproducible Environments

</div>
