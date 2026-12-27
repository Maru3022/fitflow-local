# Use Debezium's official Kafka Connect base and install only the PostgreSQL source connector.
# The upstream image's helper verifies the connector archive against the official release checksum.
FROM quay.io/debezium/connect-base:3.8.0.Final

ENV DEBEZIUM_VERSION="3.8.0.Final" \\
    POSTGRES_MD5="26d695bfbc49d683ceece6b82983845d"

RUN docker-maven-download debezium postgres "$DEBEZIUM_VERSION" "$POSTGRES_MD5"
