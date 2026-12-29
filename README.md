<div align="center">

# 🧪 FitFlow Local Runtime

**Единая локальная среда для сборки, запуска и интеграционной проверки FitFlow.**

[Архитектура платформы](https://github.com/Maru3022/project-hub) · [GitHub Actions](https://github.com/Maru3022/fitflow-local/actions)

![Docker Compose](https://img.shields.io/badge/Docker%20Compose-full%20stack-2496ED?logo=docker)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql)
![Kafka](https://img.shields.io/badge/Kafka-3.9.1-231F20?logo=apachekafka)
![Redis](https://img.shields.io/badge/Redis-7-DC382D?logo=redis)
![Elasticsearch](https://img.shields.io/badge/Elasticsearch-8-005571?logo=elasticsearch)
![PowerShell](https://img.shields.io/badge/PowerShell-scripts-5391FE?logo=powershell)

</div>

---

## 🎯 Для чего нужен этот репозиторий

Это интеграционная точка запуска FitFlow. Здесь находятся Docker Compose конфигурация, общий Dockerfile, локальный шаблон окружения, PowerShell-скрипты запуска/остановки и smoke test, который проверяет взаимодействие ключевых частей платформы через API Gateway.

**Этот репозиторий — локальный development/integration runtime, а не готовая публичная production-инфраструктура.** Внешний деплой потребует отдельной настройки TLS, ingress, сетевой изоляции, секретов, резервного копирования и эксплуатационного мониторинга.

## 🧭 Содержание

- [Что запускается](#-что-запускается)
- [Схема окружения](#-схема-окружения)
- [Быстрый старт](#-быстрый-старт)
- [Smoke test](#-интеграционный-smoke-test)
- [Полезные команды](#-полезные-команды)
- [Переменные окружения и безопасность](#-переменные-окружения-и-безопасность)
- [CI и security](#-ci-и-security)
- [Экосистема](#-экосистема-fitflow)

## 🧱 Что запускается

Compose-файл объединяет инфраструктуру, backend-сервисы и frontend. Всего в конфигурации 15 сервисов: 6 инфраструктурных компонентов, 8 backend/coordination сервисов и frontend.

| Слой | Compose service | Роль |
|---|---|---|
| Data | postgres | Реляционное хранилище |
| Cache | redis | Кэш и runtime state |
| Search | elasticsearch | Поиск |
| Messaging | kafka | Событийная шина |
| Mail testing | mailpit | Локальная проверка email |
| Tracing | zipkin | Приём distributed traces |
| Discovery | eureka-server | Service registry |
| Edge | api-gateway | HTTP entrypoint |
| Business | training-service | Тренировки и упражнения |
| Business | trains-service | Тренировочные записи и статистика |
| Business | training-nutrition | Питание |
| Business | training-notification | Уведомления |
| Coordination | saga-orchestrator | Saga workflows |
| Business | recommendation-service | Лента и рекомендации |
| UI | frontend | React frontend |

### Важное про каталоги

Compose использует относительные build contexts вида ../API_Gateway и ../Eureka-server. Репозитории сервисов должны лежать рядом с каталогом fitflow-local, а не внутри него.

## 🗺 Схема окружения

```mermaid
flowchart TB
    Browser[Browser] --> Frontend[Frontend :5173]
    Frontend --> Gateway[API Gateway :8075]
    Gateway --> Eureka[(Eureka)]
    Gateway --> Training[Training]
    Gateway --> Trains[Trains]
    Gateway --> Nutrition[Nutrition]
    Gateway --> Notification[Notification]
    Gateway --> Recommendation[Recommendation]
    Gateway --> Saga[Saga Orchestrator]

    Training --> Kafka{{Kafka}}
    Trains --> Kafka
    Nutrition --> Kafka
    Notification --> Kafka
    Recommendation --> Kafka
    Saga --> Kafka

    Training --> Postgres[(PostgreSQL)]
    Trains --> Postgres
    Nutrition --> Postgres
    Notification --> Postgres
    Saga --> Postgres
    Recommendation --> Postgres

    Recommendation --> Elasticsearch[(Elasticsearch)]
    Nutrition --> Elasticsearch
    Notification --> Mailpit[Mailpit :8025]
    Gateway --> Zipkin[Zipkin :9411]
```

### Доступные с хоста адреса

| Компонент | Адрес |
|---|---|
| Frontend | http://localhost:5173 |
| API Gateway | http://localhost:8075 |
| API Gateway health | http://localhost:8075/actuator/health |
| Mailpit UI | http://localhost:8025 |
| Zipkin UI | http://localhost:9411 |

Остальные инфраструктурные сервисы используются внутри Compose network и не обязаны публиковать порты на хост.

## ⚡ Быстрый старт

### 1. Подготовьте соседние репозитории

Ожидаемая структура:

```text
FitFlow/
├── fitflow-local/
├── API_Gateway/
├── Eureka-server/
├── Saga-Orchestrator/
├── Training-Servive/
├── Trains-Service/
├── Training-Nutrition/
├── Training_Notification/
└── Recommendation-Service/
```

Клонируйте все репозитории на одном уровне. Если уже есть checkout проектов, убедитесь, что Compose относительные пути указывают на правильные папки.

### 2. Требования

- Docker Desktop с запущенным Docker Engine
- Docker Compose plugin
- Windows PowerShell для готовых скриптов
- Достаточно памяти и свободного диска для нескольких JVM, Kafka и Elasticsearch

### 3. Запустите весь стек

Из каталога fitflow-local:

```powershell
.\start.ps1
```

Скрипт:
- создаёт .env из .env.example, если файл отсутствует;
- генерирует случайные локальные JWT, internal gateway, PostgreSQL, SMTP placeholder и Grafana secrets, если значения пустые или оставлены placeholder-значения;
- ограничивает параллельную сборку по умолчанию;
- выполняет docker compose up --build --wait;
- ждёт health checks;
- проверяет Gateway и frontend после старта.

При успешном запуске скрипт выводит адрес frontend и полезные локальные ссылки.

### 4. Проверьте интеграцию

```powershell
.\smoke-test.ps1
```

## ✅ Интеграционный smoke test

Smoke test выполняет последовательный сценарий через Gateway и проверяет основные интеграционные контракты:

1. Регистрация пользователя.
2. Получение профиля текущего пользователя.
3. Создание тренировки.
4. Получение советов и персональной рекомендации.
5. Создание и чтение meal log.
6. Создание community post.
7. Получение персональной ленты.

Скрипт использует динамический тестовый username/email, чтобы повторные локальные запуски не зависели от одного фиксированного пользователя.

> Это smoke-проверка главного пользовательского пути, а не исчерпывающий функциональный или нагрузочный тест каждого микросервиса.

## 🧰 Полезные команды

| Задача | Команда |
|---|---|
| Проверить Compose configuration | docker compose -f compose.yaml config --quiet |
| Посмотреть статус контейнеров | docker compose -f compose.yaml ps |
| Посмотреть логи Gateway | docker compose -f compose.yaml logs -f api-gateway |
| Посмотреть логи Saga | docker compose -f compose.yaml logs -f saga-orchestrator |
| Остановить окружение | .\stop.ps1 |

### Остановка

```powershell
.\stop.ps1
```

Скрипт вызывает docker compose down без удаления named volumes. Данные PostgreSQL/Elasticsearch сохраняются между обычными остановками. Не удаляйте volumes, если хотите сохранить локальное состояние.

## 🔐 Переменные окружения и безопасность

Шаблон конфигурации находится в [.env.example](.env.example). При первом запуске start.ps1 создаёт .env и генерирует случайные значения для JWT_SECRET и INTERNAL_GATEWAY_SECRET, если видит placeholder.

| Переменная | Назначение |
|---|---|
| JWT_SECRET | Локальная подпись JWT |
| INTERNAL_GATEWAY_SECRET | Отдельный секрет внутреннего доверия между компонентами |
| OPENAI_API_KEY | Необязательный ключ AI-интеграции; без него AI-пояснения могут быть отключены |
| APP_BIND_ADDRESS | Адрес привязки frontend; по умолчанию 127.0.0.1 |
| APP_PORT | Порт frontend; по умолчанию 5173 |

**Правила безопасности:**
- Не коммитьте .env и реальные credentials.
- Не используйте локальные секреты в staging/production.
- JWT_SECRET и INTERNAL_GATEWAY_SECRET должны быть независимыми случайными значениями.
- Не выставляйте dev-инфраструктуру в публичную сеть без отдельной настройки безопасности.
- В Compose Elasticsearch настроен для локального single-node сценария; это не production hardening.

## 🔍 CI и security

Проверки и сценарии GitHub Actions находятся в [.github/workflows](.github/workflows). Они дополняют локальный smoke test и могут включать валидацию Compose, сборку/проверку runtime-зависимостей, интеграционные E2E и security scanning.

Текущий статус всегда проверяйте в [GitHub Actions](https://github.com/Maru3022/fitflow-local/actions) по последнему запуску и commit SHA.

## 🔗 Экосистема FitFlow

| Репозиторий | Что предоставляет |
|---|---|
| [project-hub](https://github.com/Maru3022/project-hub) | Архитектура и карта сервисов |
| [API_Gateway](https://github.com/Maru3022/API_Gateway) | Единая точка входа |
| [Eureka-server](https://github.com/Maru3022/Eureka-server) | Service discovery |
| [Saga-Orchestrator](https://github.com/Maru3022/Saga-Orchestrator) | Распределённые workflows |
| [Training-Servive](https://github.com/Maru3022/Training-Servive) | Тренировки |
| [Trains-Service](https://github.com/Maru3022/Trains-Service) | Спортивная статистика |
| [Training-Nutrition](https://github.com/Maru3022/Training-Nutrition) | Питание |
| [Training_Notification](https://github.com/Maru3022/Training_Notification) | Уведомления |
| [Recommendation-Service](https://github.com/Maru3022/Recommendation-Service) | Рекомендации |

---

<p align="center">
  <sub>fitflow-local · build the stack · wait for health · verify the user journey</sub>
</p>

## 📊 Локальный мониторинг и алёрты

Локальный runtime включает Prometheus, Alertmanager и Grafana. После запуска доступны:

- Prometheus: http://localhost:9090
- Alertmanager: http://localhost:9093
- Grafana: http://localhost:3000

Учётные данные Grafana задаются в `.env`. `start.ps1` генерирует случайный `GRAFANA_ADMIN_PASSWORD`, если значение не задано. Prometheus собирает метрики Gateway, Training, Trains и Recommendation; остальные сервисы пока контролируются через health checks и tracing, а не через Prometheus exporter.

Начальные правила оповещают о недоступности scrape target API Gateway, повышенной доле HTTP 5xx и p95 latency. Локальные уведомления отправляются в Mailpit и доступны в http://localhost:8025.

Это локальная observability-конфигурация, а не готовый production receiver. Перед серверным развёртыванием нужно заменить Mailpit на реальный SMTP/webhook receiver, настроить защищённый доступ к Grafana/Prometheus/Alertmanager и добавить отдельные правила под Kafka lag, DLT, Outbox/Saga backlog, БД и Redis.
