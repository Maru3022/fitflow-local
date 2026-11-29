# FitFlow — отчёт об оценке миграции Spring Boot 4

## Вывод

Миграция проверена на изолированных локальных ветках с поддерживаемой официальной парой Spring Boot 4.0.10 / Spring Cloud 2025.1.5. Компиляция production- и test-кода прошла во всех восьми сервисах, но `mvn verify` завершился ошибкой в трёх сервисах. Это не готовый к принятию релиз: миграция нарушает тестовые контексты Jackson/Kafka, а межсервисные API, Kafka events и runtime-поведение не проверены.

Не рекомендую принимать major migration целиком сейчас. CVE Spring Boot CVE-2026-22731 и CVE-2026-22733 исправляются также на линии Boot 3.5 (начиная с 3.5.12); CVE Spring Framework CVE-2026-22735 и CVE-2026-22737 — начиная с Framework 6.2.17. Для большинства находок доступен менее масштабный путь через Boot 3.5.x / Cloud 2025.0.x. CVE-2026-47884, CVE-2026-47890 и CVE-2026-47892 в advisory исправлены в OSS начиная с Framework 7.0.9; исправления на ветке 6.2.20 указаны как Enterprise Support Only. Эти три CVE требуют отдельного решения по OSS-патчу или риску, но их Trivy/GitHub severity расходится с официальными Spring advisory, а условия эксплуатации не подтверждены в коде.

## Версионная совместимость

Официальная [матрица Spring Cloud](https://spring.io/projects/spring-cloud#overview) указывает:

| Spring Cloud train | Поддерживаемая Spring Boot линия |
|---|---|
| 2025.1.x | Boot 4.0.x; Boot 4.1.x начиная с Cloud 2025.1.2 |
| 2025.0.x | Boot 3.5.x |
| 2024.0.x | Boot 3.4.x |
| 2023.0.x | Boot 3.2.x и 3.3.x начиная с 2023.0.2 |

Boot 4.2.0 / Cloud 2026.0.0 из раннего эксперимента не использованы в поддерживаемом кандидате: пара не указана в просмотренной официальной матрице совместимости. Наличие артефактов в Maven Central само по себе не подтверждает официальную совместимость. Для текущих кандидатов выбрана документированная пара 4.0.10 / 2025.1.5.

Java target не менялся ни в одном сервисе. Варианты ниже основаны на исходном `origin/main`; `—` означает, что сервис не использовал Spring Cloud BOM.

| Сервис | Boot до → кандидат | Cloud до → кандидат | Java до → кандидат |
|---|---|---|---|
| API_Gateway | 3.4.2 → 4.0.10 | 2024.0.0 → 2025.1.5 | 21 → 21 |
| Eureka-server | 3.4.2 → 4.0.10 | 2024.0.0 → 2025.1.5 | 21 → 21 |
| Recommendation-Service | 3.4.2 → 4.0.10 | 2024.0.0 → 2025.1.5 | 21 → 21 |
| Saga-Orchestrator | 3.2.5 → 4.0.10 | 2023.0.2 → 2025.1.5 | 17 → 17 |
| Training-Nutrition | 3.4.2 → 4.0.10 | 2024.0.0 → 2025.1.5 | 21 → 21 |
| Training-Servive | 3.5.0 → 4.0.10 | — → — | 17 → 17 |
| Training-Notification | 3.4.13 → 4.0.10 | — → — | 17 → 17 |
| Trains-Service | 3.4.2 → 4.0.10 | — → — | 21 → 21 |

## CVE и оценка более узкого исправления

Статус «до» относится к открытым GitHub code-scanning alerts на опубликованных исходных ветках. Значения установленной версии взяты из этих alert messages. Статус «кандидат» относится к resolved Maven dependency tree, а не к успешному повторному security scan.

| CVE | Затронутая версия до | Версия в Boot 4 кандидате | Severity Spring advisory | До | После в кандидате | Исправление без Boot 4 |
|---|---|---|---|---|---|---|
| CVE-2026-22731 | Boot 3.4.2, 3.5.0 и 3.4.13 в alerts | Boot 4.0.10 | HIGH | Alert открыт; уязвимые линии включают указанные версии | Версия новее официально исправленной 4.0.4; сканером на кандидате не подтверждено | Да: Boot 3.5.12 |
| CVE-2026-22733 | Boot 3.4.2, 3.5.0 и 3.4.13 в alerts | Boot 4.0.10 | HIGH | Alert открыт | Версия новее официально исправленной 4.0.4; сканером не подтверждено | Да: Boot 3.5.12 |
| CVE-2026-22735 | Spring Framework 6.1.6 / 6.2.2 / 6.2.7 / 6.2.15 в alerts | Spring Framework 7.0.11 | LOW | Alert открыт на затронутых версиях | Выше OSS fix 7.0.6; сканером не подтверждено | Да: Framework 6.2.17; Boot 3.5.16 управляет 6.2.19 |
| CVE-2026-22737 | Spring Framework 6.1.6 / 6.2.2 / 6.2.7 / 6.2.15 в alerts | Spring Framework 7.0.11 | MEDIUM | Alert открыт на затронутых версиях | Выше OSS fix 7.0.6; сканером не подтверждено | Да: Framework 6.2.17; Boot 3.5.16 управляет 6.2.19 |
| CVE-2026-47884 | Spring Framework 6.1.6 / 6.2.2 / 6.2.7 / 6.2.15 в alerts | Spring Framework 7.0.11 | MEDIUM | Alert открыт на затронутых версиях | Выше OSS fix 7.0.9; сканером не подтверждено | 6.2.20 указана только для Enterprise Support; иначе — зафиксировать условия эксплуатации/риск либо перейти на Framework 7 |
| CVE-2026-47890 | Spring Framework 6.2.2 / 6.2.7 / 6.2.15 в alerts | Spring Framework 7.0.11 | LOW | Alert открыт на затронутых версиях | Выше OSS fix 7.0.9; сканером не подтверждено | 6.2.20 указана только для Enterprise Support; иначе — зафиксировать условия эксплуатации/риск либо перейти на Framework 7 |
| CVE-2026-47892 | Spring WebFlux 6.2.2 в alerts | Spring Framework 7.0.11 | MEDIUM | Alert открыт на затронутой версии | Выше OSS fix 7.0.9; сканером не подтверждено | 6.2.20 указана только для Enterprise Support; иначе — проверить условие WebFlux functional endpoints вместе с DispatcherServlet либо перейти на Framework 7 |

Официальные advisories: [22731](https://spring.io/security/cve-2026-22731), [22733](https://spring.io/security/cve-2026-22733), [22735](https://spring.io/security/cve-2026-22735), [22737](https://spring.io/security/cve-2026-22737), [47884](https://spring.io/security/cve-2026-47884), [47890](https://spring.io/security/cve-2026-47890), [47892](https://spring.io/security/cve-2026-47892).

GitHub/Trivy alerts показывают CRITICAL для CVE-2026-47884/47890/47892, тогда как Spring публикует соответственно MEDIUM/LOW/MEDIUM. В severity-оценке использована официальная Spring advisory; расхождение требует сверки с исходным SARIF/Trivy database и не считается устранённым фактом. Spring указывает специальные prerequisites для CVE-2026-47884 (включая `XsltView` и широкое MVC mapping), CVE-2026-47890 (SSE с view fragments) и CVE-2026-47892 (WebFlux functional endpoints в определённой конфигурации). В исходном коде не найдено `XsltView`, SSE view fragments или явного использования соответствующих сценариев; полноценная проверка runtime mapping и CVE-2026-47892 не выполнена.

Остальные опубликованные CRITICAL/HIGH dependency и container findings этим набором CVE не исчерпываются. Их нельзя считать исправленными миграцией: локальный Trivy POM scan не дал надёжного анализа транзитивных зависимостей, а scan собранных Boot JAR не распознал language-specific files. Code-scanning alerts на GitHub относятся к текущим remote/base версиям и не являются повторной проверкой локальных кандидатов.

## Изменения по сервисам

Везде изменены `pom.xml` и версии управляемых зависимостей; Java и бизнес API намеренно не менялись. Указанные SHA — реальные текущие commit SHA веток, но это базовые commits от `origin/main`; изменений миграции в этих commits нет. Все кандидаты остаются незакоммиченными.

| Сервис | Локальная ветка и SHA | Файлы с локальными изменениями | Дополнительные dependency/API изменения |
|---|---|---|---|
| API_Gateway | `tech/spring-boot-4-migration` — `564dd075796f48724f8c0c589696ec13a76142da` | `pom.xml` | Gateway starter → `spring-cloud-starter-gateway-server-webflux`; Boot/Cloud BOM обновлены |
| Eureka-server | `tech/spring-boot-4-migration` — `13a8619e714d7c29f23924c6fa68b2fa36b9d8c5` | `pom.xml`; `src/test/java/com/example/eurekaserver/EurekaServerApplicationTests.java` | Добавлены `spring-boot-resttestclient` и `spring-boot-restclient` test dependencies; тест переведён на новый пакет `TestRestTemplate` |
| Recommendation-Service | `tech/spring-boot-4-migration` — `1747f69dea495b5017b948f73d38e5b507648a85` | `pom.xml` | Parent Boot и Cloud BOM обновлены; прямых изменений API/event кода нет |
| Saga-Orchestrator | `tech/spring-boot-4-migration` — `8e79c38a55d7e900b67e1459d166f9859c66d4d3` | `pom.xml`; `src/main/java/org/example/config/SagaMessagingConfig.java`; `src/test/java/controller/SagaControllerTest.java`; `src/test/java/repository/SagaStateRepositoryTest.java` | `spring-kafka` → `spring-boot-starter-kafka`; добавлен `spring-boot-starter-webmvc-test`; KafkaProperties package/API и test mocking обновлены |
| Training-Nutrition | `tech/spring-boot-4-migration` — `aee93a94dd097e502277324e01f9752a0d1cc97e` | `pom.xml`; `src/main/java/com/example/trainingnutrition/config/NutritionKafkaConfig.java`; `src/main/java/com/example/trainingnutrition/config/SagaMessagingConfig.java`; `src/main/java/com/example/trainingnutrition/outbox/OutboxKafkaConfig.java` | `spring-kafka` → `spring-boot-starter-kafka`; KafkaProperties package and builder API updated |
| Training-Servive | `tech/spring-boot-4-migration` — `a6ec114b031ec91d25d11637035b235585b8d611` | `pom.xml`; `src/main/java/com/example/training_service/config/SagaMessagingConfig.java`; `src/main/java/com/example/training_service/outbox/OutboxKafkaConfig.java`; `src/test/java/com/example/training_service/TrainingServiceApplicationTests.java`; `src/test/java/com/example/training_service/service/TrainingControllerTest.java` | `spring-kafka` → `spring-boot-starter-kafka`; added `spring-boot-starter-webmvc-test`; Boot 4 auto-configuration packages and test mocking updated; Jackson 2/3 context regression remains |
| Training-Notification | `tech/spring-boot-4-migration` — `ecc9d6220181c5bf28e25782dc345dd00232a293` | `pom.xml`; `src/main/java/com/example/training_notification/config/NotificationKafkaConfig.java`; `src/main/java/com/example/training_notification/config/SagaMessagingConfig.java`; `src/main/java/com/example/training_notification/saga/outbox/OutboxKafkaConfig.java` | PostgreSQL 42.7.7 → 42.7.12; Spring Kafka 3.3.14 → Boot-managed Kafka starter; Testcontainers Kafka/PostgreSQL modules; Snappy 1.1.10.9 |
| Trains-Service | `tech/spring-boot-4-migration` — `76471c4f51649e0d8975832d15bcc46cd1f963b3` | `pom.xml`; `src/main/java/com/example/trainsservice/TrainsServiceApplication.java`; `src/main/java/com/example/trainsservice/config/SagaMessagingConfig.java`; `src/test/java/com/example/trainsservice/TrainControllerTest.java`; `src/test/java/com/example/trainsservice/exception/GlobalExceptionHandlerTest.java`; `src/test/java/com/example/trainsservice/service/config/ConfigBeansTest.java` | `spring-kafka` → `spring-boot-starter-kafka`; added `spring-boot-starter-webmvc-test`; `EntityScan`, KafkaProperties and `ResponseEntity` APIs updated |

### Полученные dependency versions кандидатов

- Spring Framework 7.0.11; Spring Security 7.0.9 (где используется); Spring Data Commons 4.0.9.
- Spring Kafka 4.0.9 и Kafka clients 4.1.2 (где включены).
- Hibernate ORM 7.2.25.Final (где JPA используется).
- Boot Jackson 3 databind 3.1.8; отдельные зависимости Jackson 2 databind 2.21.8 также присутствуют в нескольких деревьях.
- Micrometer 1.16.9; OpenTelemetry API 1.55.0 там, где он присутствует.
- Trivy/ Maven dependency scan не дал достоверного CVE verdict для этих деревьев.

## Совместимость и API/форматы

| Область | Проверенный результат | Ограничение |
|---|---|---|
| Spring Security, JWT, CORS | API Gateway компилируется; 5 unit tests прошли | HTTP auth/JWT/CORS интеграционные сценарии не запускались |
| Spring Cloud Gateway | Новый WebFlux gateway starter разрешается и компилируется | Нет реального proxy/discovery runtime теста |
| Eureka | 3 теста прошли | Нет регистрации/обнаружения сервисов в runtime |
| Kafka producers/consumers | Producer/consumer конфигурации обновлены до Boot 4 API; компиляция прошла | Нет broker runtime, retry/DLT recovery и rebalance тестов |
| Kafka serializers/deserializers и event schema | В candidate diff схемы событий намеренно не менялись | Межсервисная сериализация/десериализация не проверена |
| Retry/DLT | Существующая конфигурация компилируется | Фактическое повторное потребление и DLT не проверены |
| Hibernate/JPA/транзакции | Hibernate 7.2.25.Final разрешён для проектов с JPA; test compilation прошёл | Нет полного DB runtime/rollback/миграционного теста |
| Jackson/JSON | Разрешаются Jackson 3.1.8 и Jackson 2.21.8 | Training-Servive по-прежнему требует Jackson 2 `ObjectMapper` в `RedisConfig`, тогда как Boot 4 конфигурирует Jackson 3; его `spring.jackson.serialization.write-dates-as-timestamps` также не связывается с Jackson 3 enum. Это подтвержденная причина контекстных ошибок |
| Actuator/Micrometer/Prometheus | Micrometer 1.16.9 разрешается | Нет HTTP проверки Actuator/Prometheus и конфигурации экспортёра |
| OpenTelemetry | API 1.55.0 присутствует в некоторых dependency trees | Collector/export/runtime не проверялись |
| Testcontainers | Testcontainers 2.0.5 разрешён для Training-Notification | Тестов с `@Testcontainers`/`@Container` не обнаружено; контейнерные сценарии не подтверждены |
| Feign / Liquibase | Dependency tree не показывает `feign-core` или `liquibase-core` | Не применяются в проверенных candidate деревьях |

Миграционные изменения не меняют намеренно межсервисные REST контракты и Kafka event schemas. Их фактическая wire compatibility не подтверждена без запуска сервисов и контрактных тестов.

## Maven test/verify

`test-compile` завершился успешно во всех восьми сервисах. Ни один тест не отключался. Число `@Test` методов в исходниках до/после не изменилось: 231; полный baseline test execution на исходных версиях не запускался, поэтому сравнить число фактически обнаруженных тестов до/после нельзя.

| Сервис | Surefire: tests / failures / errors / skipped | Failsafe | `mvn verify` |
|---|---:|---:|---|
| API_Gateway | 5 / 0 / 0 / 0 | 0 | exit 0 |
| Eureka-server | 3 / 0 / 0 / 0 | 0 | exit 0 |
| Recommendation-Service | 100 / 0 / 9 / 0 | 0 | exit 1 |
| Saga-Orchestrator | 26 / 0 / 0 / 0 | 1 тест, успешен | exit 0 |
| Training-Nutrition | 8 / 0 / 0 / 0 | 0 | exit 0 |
| Training-Servive | 17 / 0 / 11 / 0 | 0 | exit 1 |
| Training-Notification | 6 / 0 / 0 / 0 | 0 | exit 0 |
| Trains-Service | 58 / 0 / 8 / 0 | 0 | exit 1 |
| **Всего** | **223 Surefire + 1 Failsafe; 0 failures, 28 errors, 0 skipped** | **1** | **5 успешных / 3 неуспешных** |

Зафиксированные причины:

- Recommendation-Service: контекст не создаётся из-за отсутствующего `kafkaListenerContainerFactory`.
- Training-Servive: Jackson 2/3 bean/configuration несовместимость и связанные context errors.
- Trains-Service: context/integration errors; среди них NPE при получении фазы от отсутствующего `MessageListenerContainer`.

Полные журналы находятся в `D:\FitFlowMavenMigrationCache\<service>-boot4-supported-verify.log` и соответствующих `target\surefire-reports` в candidate worktree. Ошибки не интерпретируются как бизнес-регрессии до baseline сравнения; но являются блокирующими регрессиями кандидата, которые нужно устранить или объяснить до принятия миграции.

## Security scanner и оставшиеся риски

- GitHub Actions для этих локальных веток не запускались. Успешный remote CI не заявляется.
- Trivy POM scan не дал полного результата по transitives; Trivy JAR scan не распознал language-specific содержимое. Security статус после миграции **не подтверждён**.
- CodeQL локально не запускался. Gitleaks/CodeQL результат для этих candidate веток не получен.
- Все прежние CVE, не перечисленные в таблице, и остальные HIGH/CRITICAL dependency/image findings остаются открытыми/непроверенными.
- Дополнительный runtime test обязателен для Gateway auth/CORS, Eureka discovery, Kafka event compatibility/retry/DLT, PostgreSQL/JPA transactions, Jackson JSON payloads, Actuator/Prometheus и service-to-service API.

## Рекомендация и состояние Git

1. Сначала подготовить точечную ветку обновления сервисов на Boot 3.5.12 или более поздний проверенный Boot 3.5.x с Cloud 2025.0.x, если используемый сервис применяет Spring Cloud. Эта пара официально поддерживается; Boot CVE-2026-22731/22733 и Framework CVE-2026-22735/22737 исправляются без Boot 4.
2. По CVE-2026-47884/47890/47892 принять отдельное решение: подтвердить Enterprise patch 6.2.20, принять документированный риск при отсутствии уязвимых функций, либо продолжить Boot 4 migration только после устранения всех тестовых ошибок и end-to-end проверок. Не принимать migration ради завышенной Trivy severity без сверки с официальными advisories.
3. До этого не добавлять Boot 4 ветки в merge order. Они отделены от Nginx/Kafka/Kubernetes/Gateway исправлений.

Все восемь `tech/spring-boot-4-migration` worktrees расположены в `D:\FitFlowWorktrees\<repo>-spring-boot-4-migration`. На ветках нет migration commits: указанные SHA — base commits от `origin/main`, изменения не закоммичены. Ранее существующие `security/boot4-migration` worktrees/изменения на Boot 4.2.0 / Cloud 2026.0.0 сохранены отдельно и не объединялись с новым кандидатом. Ни одна ветка не опубликована.

Будущие команды публикации — только после отдельного разрешения, review, локальных commits и повторного полного CI:

```powershell
git -C D:\FitFlowWorktrees\API_Gateway-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Eureka-server-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Recommendation-Service-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Saga-Orchestrator-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Training-Nutrition-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Training-Servive-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Training-Notification-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
git -C D:\FitFlowWorktrees\Trains-Service-spring-boot-4-migration push -u origin tech/spring-boot-4-migration
```

Эти команды не выполнялись. Текущий статус миграционных кандидатов: «Исправлено локально, ожидает push и проверки CI».
