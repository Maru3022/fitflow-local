# Local Temporal runtime

This is an opt-in development overlay for the Temporal CreateProgram workflow. It runs the official Temporal CLI development server in Docker and configures Saga Orchestrator to connect to it.

## Prerequisites

1. Clone the FitFlow service repositories as siblings of `fitflow-local`, as expected by `compose.yaml`.
2. Use the default branch of Saga Orchestrator; the Temporal implementation and the required security hardening have been merged there.
3. Create `.env` from `.env.example` and provide local secrets.

## Start

Validate the merged Compose model first:

```bash
docker compose -f compose.yaml -f compose.temporal.yaml config --quiet
```

Start the full local stack with the Temporal profile:

```bash
docker compose -f compose.yaml -f compose.temporal.yaml up -d --build
```

Temporal endpoints are bound to loopback only:

- gRPC: `127.0.0.1:7233`
- Web UI: `http://127.0.0.1:8233`

The overlay sets `SPRING_PROFILES_ACTIVE=temporal` and `TEMPORAL_ADDRESS=temporal:7233` for Saga Orchestrator. The application starts its Worker when the Temporal profile is active.

## Stop

Stop the stack without deleting named volumes:

```bash
docker compose -f compose.yaml -f compose.temporal.yaml stop
```

## Scope and limitations

- The pinned `temporalio/temporal:1.10.2` image runs Temporal's development server, not a production self-hosted deployment.
- The development server is intended for local development and CI smoke checks. It does not provide production HA or an independently managed durable database.
- The Temporal workflow tests in Saga Orchestrator use an embedded Kafka broker and test participant adapters. This Compose overlay connects a real local Temporal server to the Saga Worker, but it does not by itself prove the full real-participant business workflow.
- This overlay does not change the default Compose stack. Use both Compose files explicitly when Temporal is needed.
