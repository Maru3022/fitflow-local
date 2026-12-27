\getenv replication_password DEBEZIUM_POSTGRES_REPLICATION_PASSWORD
CREATE ROLE debezium_replication WITH LOGIN REPLICATION PASSWORD :'replication_password';
CREATE TABLE IF NOT EXISTS public.outbox_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    aggregate_id VARCHAR(255) NOT NULL,
    aggregate_type VARCHAR(255) NOT NULL,
    event_type VARCHAR(255) NOT NULL,
    payload TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);
GRANT CONNECT ON DATABASE saga_orchestrator TO debezium_replication;
GRANT USAGE ON SCHEMA public TO debezium_replication;
GRANT SELECT ON TABLE public.outbox_events TO debezium_replication;
CREATE PUBLICATION dbz_outbox FOR TABLE public.outbox_events;
