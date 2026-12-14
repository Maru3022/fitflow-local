# syntax=docker/dockerfile:1.7
FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /src
COPY . .
RUN --mount=type=cache,target=/root/.m2,sharing=locked \
    set -eu; \
    attempt=1; \
    until mvn -B -ntp \
        -Dmaven.wagon.http.retryHandler.count=10 \
        -Dmaven.wagon.http.retryHandler.requestSentEnabled=true \
        clean package -DskipTests; do \
      if [ "$attempt" -ge 4 ]; then exit 1; fi; \
      sleep "$((attempt * 20))"; \
      attempt=$((attempt + 1)); \
    done && \
    mkdir /out && \
    (find target -maxdepth 1 -name '*-exec.jar' | grep . || find target -maxdepth 1 -name '*.jar' ! -name '*-sources.jar' ! -name '*-javadoc.jar') > /out/jars && \
    test "$(wc -l < /out/jars)" -eq 1 && \
    cp "$(cat /out/jars)" /out/app.jar

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
RUN addgroup -S spring && adduser -S spring -G spring
COPY --from=build --chown=spring:spring /out/app.jar app.jar
USER spring
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "/app/app.jar"]
