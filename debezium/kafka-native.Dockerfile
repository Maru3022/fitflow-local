# Local-development-only Kafka broker using Apache's GraalVM native image.
# Match the Kafka broker version tested by Debezium Connect 3.7.1.Final.
FROM apache/kafka-native:4.4.0

USER root
RUN apk upgrade --no-cache && apk add --no-cache netcat-openbsd
USER appuser
