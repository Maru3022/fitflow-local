# Use Debezium's official Kafka Connect base and install only the PostgreSQL source connector.
# The upstream image's helper verifies the connector archive against the official release checksum.
FROM quay.io/debezium/connect-base:3.8.0.Final

ENV DEBEZIUM_VERSION=3.8.0.Final POSTGRES_MD5=26d695bfbc49d683ceece6b82983845d

RUN set -eux; \
    docker-maven-download debezium postgres "$DEBEZIUM_VERSION" "$POSTGRES_MD5"; \
    workdir="$(mktemp -d)"; \
    curl_retry() { curl -fsSL --retry 6 --retry-delay 2 --retry-max-time 120 "$@"; }; \
    fetch_maven() { \
      group_path="$1"; artifact="$2"; version="$3"; \
      file="${artifact}-${version}.jar"; \
      url="https://repo.maven.apache.org/maven2/${group_path}/${artifact}/${version}/${file}"; \
      curl_retry "$url" -o "$workdir/$file"; \
      if curl_retry "$url.sha256" -o "$workdir/$file.checksum"; then \
        checksum_tool=sha256sum; \
      elif curl_retry "$url.sha512" -o "$workdir/$file.checksum"; then \
        checksum_tool=sha512sum; \
      else \
        curl_retry "$url.sha1" -o "$workdir/$file.checksum"; \
        checksum_tool=sha1sum; \
      fi; \
      expected="$(awk '{print $1}' "$workdir/$file.checksum")"; \
      printf '%s  %s\n' "$expected" "$workdir/$file" | "$checksum_tool" -c -; \
    }; \
    fetch_maven org/apache/kafka kafka-clients 4.4.0; \
    fetch_maven at/yawk/lz4 lz4-java 1.11.4; \
    fetch_maven org/xerial/snappy snappy-java 1.1.10.9; \
    for artifact in netty-common netty-buffer netty-transport netty-resolver netty-codec netty-handler netty-codec-http netty-codec-http2 netty-resolver-dns netty-transport-native-unix-common; do \
      fetch_maven io/netty "$artifact" 4.1.137.Final; \
    done; \
    find /kafka -type f \( -name 'kafka-clients-*.jar' -o -name 'lz4-java-*.jar' -o -name 'snappy-java-*.jar' -o -name 'netty-common-*.jar' -o -name 'netty-buffer-*.jar' -o -name 'netty-transport-*.jar' -o -name 'netty-resolver-*.jar' -o -name 'netty-codec-*.jar' -o -name 'netty-handler-*.jar' -o -name 'netty-codec-http-*.jar' -o -name 'netty-codec-http2-*.jar' -o -name 'netty-resolver-dns-*.jar' -o -name 'netty-transport-native-unix-common-*.jar' \) -delete; \
    install -m 0644 "$workdir"/*.jar /kafka/libs/; \
    rm -rf "$workdir"

# Run Kafka Connect without root privileges.
USER 1001:1001
