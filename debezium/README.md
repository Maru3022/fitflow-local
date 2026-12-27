# Local Debezium outbox runtime

This overlay runs an isolated PostgreSQL instance with logical replication, a single-node Kafka 4.3.1 KRaft broker, and Debezium Connect 3.7.1.Final. Debezium 3.7.1.Final is built against Kafka Connect 4.3.1 and is tested with Kafka broker 4.3.1. It does not replace or expose the main FitFlow PostgreSQL/Kafka services.

Set unique local-only credentials in your shell before starting the profile:

```powershell
$env:DEBEZIUM_POSTGRES_APP_PASSWORD = Read-Host "Debezium PostgreSQL app password"
$env:DEBEZIUM_POSTGRES_REPLICATION_PASSWORD = Read-Host "Debezium replication password"
docker compose -f compose.debezium.yml up -d --wait
./debezium/register-outbox.ps1
```

The Connect REST API is bound to loopback at `127.0.0.1:8083`. The connector JSON contains no password; the registration script injects the replication password from the environment and uses the idempotent Connect configuration endpoint.

The isolated database creates a minimal `public.outbox_events` table and logical publication for connector testing. Debezium Connect 3.7.1.Final is paired with Kafka 4.3.1. Stop the profile without deleting its persistent volume with:

```powershell
docker compose -f compose.debezium.yml down
```

Remove the named `debezium-postgres-data` volume only when intentionally resetting the local CDC test data.
