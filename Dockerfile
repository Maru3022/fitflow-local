# syntax=docker/dockerfile:1.7
FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /src
COPY . .

# Prefer the Google-hosted Maven Central mirror to avoid rate limits on the
# canonical Central endpoint. Keep canonical Central as a fallback.
RUN --mount=type=cache,target=/root/.m2,sharing=locked <<'EOF'
set -eu

cat > /tmp/fitflow-maven-settings.xml <<'SETTINGS'
<settings>
  <profiles>
    <profile>
      <id>fitflow-central-mirror-with-fallback</id>
      <repositories>
        <repository>
          <id>fitflow-gcs-maven-central</id>
          <name>Google Cloud Storage Maven Central mirror</name>
          <url>https://maven-central.storage-download.googleapis.com/maven2/</url>
          <releases>
            <enabled>true</enabled>
          </releases>
          <snapshots>
            <enabled>false</enabled>
          </snapshots>
        </repository>
        <repository>
          <id>fitflow-central-fallback</id>
          <name>Maven Central fallback</name>
          <url>https://repo.maven.apache.org/maven2/</url>
          <releases>
            <enabled>true</enabled>
          </releases>
          <snapshots>
            <enabled>false</enabled>
          </snapshots>
        </repository>
      </repositories>
      <pluginRepositories>
        <pluginRepository>
          <id>fitflow-gcs-maven-central-plugins</id>
          <name>Google Cloud Storage Maven Central mirror</name>
          <url>https://maven-central.storage-download.googleapis.com/maven2/</url>
          <releases>
            <enabled>true</enabled>
          </releases>
          <snapshots>
            <enabled>false</enabled>
          </snapshots>
        </pluginRepository>
        <pluginRepository>
          <id>fitflow-central-plugins-fallback</id>
          <name>Maven Central plugin fallback</name>
          <url>https://repo.maven.apache.org/maven2/</url>
          <releases>
            <enabled>true</enabled>
          </releases>
          <snapshots>
            <enabled>false</enabled>
          </snapshots>
        </pluginRepository>
      </pluginRepositories>
    </profile>
  </profiles>
  <activeProfiles>
    <activeProfile>fitflow-central-mirror-with-fallback</activeProfile>
  </activeProfiles>
</settings>
SETTINGS

attempt=1
until mvn -s /tmp/fitflow-maven-settings.xml -B -ntp \
    -Dmaven.wagon.http.retryHandler.count=10 \
    -Dmaven.wagon.http.retryHandler.requestSentEnabled=true \
    clean package -DskipTests; do
  if [ "$attempt" -ge 4 ]; then
    exit 1
  fi
  sleep "$((attempt * 20))"
  attempt=$((attempt + 1))
done

mkdir /out
(find target -maxdepth 1 -name '*-exec.jar' | grep . || find target -maxdepth 1 -name '*.jar' ! -name '*-sources.jar' ! -name '*-javadoc.jar') > /out/jars
test "$(wc -l < /out/jars)" -eq 1
cp "$(cat /out/jars)" /out/app.jar
EOF

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
RUN addgroup -S spring && adduser -S spring -G spring
COPY --from=build --chown=spring:spring /out/app.jar app.jar
USER spring
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75.0", "-jar", "/app/app.jar"]
