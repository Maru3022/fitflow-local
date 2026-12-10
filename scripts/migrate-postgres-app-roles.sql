\\getenv training_password TRAINING_DB_PASSWORD
\\getenv trains_password TRAINS_DB_PASSWORD
\\getenv nutrition_password NUTRITION_DB_PASSWORD
\\getenv notification_password NOTIFICATION_DB_PASSWORD
\\getenv saga_password SAGA_DB_PASSWORD
\\getenv recommendation_password RECOMMENDATION_DB_PASSWORD

SELECT format('CREATE ROLE training_app LOGIN PASSWORD %L', :'training_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'training_app');
\\gexec
ALTER ROLE training_app WITH LOGIN PASSWORD :'training_password';
ALTER DATABASE training_db OWNER TO training_app;
REVOKE ALL ON DATABASE training_db FROM PUBLIC;

SELECT format('CREATE ROLE trains_app LOGIN PASSWORD %L', :'trains_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'trains_app');
\\gexec
ALTER ROLE trains_app WITH LOGIN PASSWORD :'trains_password';
ALTER DATABASE trains_db OWNER TO trains_app;
REVOKE ALL ON DATABASE trains_db FROM PUBLIC;

SELECT format('CREATE ROLE nutrition_app LOGIN PASSWORD %L', :'nutrition_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nutrition_app');
\\gexec
ALTER ROLE nutrition_app WITH LOGIN PASSWORD :'nutrition_password';
ALTER DATABASE nutrition_db OWNER TO nutrition_app;
REVOKE ALL ON DATABASE nutrition_db FROM PUBLIC;

SELECT format('CREATE ROLE notification_app LOGIN PASSWORD %L', :'notification_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'notification_app');
\\gexec
ALTER ROLE notification_app WITH LOGIN PASSWORD :'notification_password';
ALTER DATABASE notification_db OWNER TO notification_app;
REVOKE ALL ON DATABASE notification_db FROM PUBLIC;

SELECT format('CREATE ROLE saga_app LOGIN PASSWORD %L', :'saga_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'saga_app');
\\gexec
ALTER ROLE saga_app WITH LOGIN PASSWORD :'saga_password';
ALTER DATABASE saga_orchestrator OWNER TO saga_app;
REVOKE ALL ON DATABASE saga_orchestrator FROM PUBLIC;

SELECT format('CREATE ROLE recommendation_app LOGIN PASSWORD %L', :'recommendation_password') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'recommendation_app');
\\gexec
ALTER ROLE recommendation_app WITH LOGIN PASSWORD :'recommendation_password';
ALTER DATABASE recommendation_db OWNER TO recommendation_app;
REVOKE ALL ON DATABASE recommendation_db FROM PUBLIC;

REVOKE ALL ON DATABASE postgres FROM PUBLIC;
