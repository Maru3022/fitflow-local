CREATE ROLE debezium_replication WITH LOGIN REPLICATION PASSWORD 'fitflow-local-placeholder';
GRANT CONNECT ON DATABASE saga_orchestrator TO debezium_replication;
GRANT USAGE ON SCHEMA public TO debezium_replication;
GRANT SELECT ON TABLE public.outbox_events TO debezium_replication;
CREATE PUBLICATION dbz_outbox FOR TABLE public.outbox_events;
