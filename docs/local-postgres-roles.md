# Локальные PostgreSQL-роли

Каждый микросервис получает собственную login-role и собственную базу данных. Пароли берутся из локального `.env`; ни пароли, ни сгенерированные Secret-манифесты в Git не сохраняются.

## Новый пустой volume

При первом запуске PostgreSQL контейнер автоматически выполняет `init.sql`: создаёт шесть сервисных ролей и базы, назначает каждой роли владельцем только её базу и закрывает доступ PUBLIC к базам.

`fitflow` остаётся административным PostgreSQL-пользователем для локального bootstrap и миграций; приложения его не получают.

## Уже существующий volume

PostgreSQL не повторяет `init.sql` для уже инициализированного data volume. Чтобы сохранить данные:

1. Добавьте в `.env` случайные значения для `POSTGRES_PASSWORD`, `TRAINING_DB_PASSWORD`, `TRAINS_DB_PASSWORD`, `NUTRITION_DB_PASSWORD`, `NOTIFICATION_DB_PASSWORD`, `SAGA_DB_PASSWORD` и `RECOMMENDATION_DB_PASSWORD`.
2. Запустите только базу, не поднимая микросервисы: `docker compose up -d postgres`.
3. Выполните migration SQL от существующего локального admin пользователя:

```bash
docker compose exec -T postgres psql -U fitflow -d postgres -v ON_ERROR_STOP=1 -f /migrations/migrate-postgres-app-roles.sql
```

4. Запустите остальные сервисы: `docker compose up -d`.

Миграция идемпотентно создаёт недостающие роли, меняет пароли на значения из `.env`, передаёт владельца соответствующей базы сервисной роли и отзывает доступ PUBLIC. Она не удаляет базы, таблицы или volumes.

Не запускайте миграцию против production базы. Для staging/production используйте штатный secret manager и утверждённую процедуру ротации.
