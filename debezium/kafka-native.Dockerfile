# Local-development-only Kafka broker using Apache's GraalVM native image.
# This avoids a JVM runtime; the upstream documents this image for local testing.
FROM apache/kafka-native:4.4.0

USER root
RUN apk upgrade --no-cache && apk add --no-cache netcat-openbsd
USER appuser
