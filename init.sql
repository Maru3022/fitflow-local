\\getenv training_password TRAINING_DB_PASSWORD
\\getenv trains_password TRAINS_DB_PASSWORD
\\getenv nutrition_password NUTRITION_DB_PASSWORD
\\getenv notification_password NOTIFICATION_DB_PASSWORD
\\getenv saga_password SAGA_DB_PASSWORD
\\getenv recommendation_password RECOMMENDATION_DB_PASSWORD

CREATE ROLE training_app LOGIN PASSWORD :'training_password';
CREATE DATABASE training_db OWNER training_app;
REVOKE ALL ON DATABASE training_db FROM PUBLIC;

CREATE ROLE trains_app LOGIN PASSWORD :'trains_password';
CREATE DATABASE trains_db OWNER trains_app;
REVOKE ALL ON DATABASE trains_db FROM PUBLIC;

CREATE ROLE nutrition_app LOGIN PASSWORD :'nutrition_password';
CREATE DATABASE nutrition_db OWNER nutrition_app;
REVOKE ALL ON DATABASE nutrition_db FROM PUBLIC;

CREATE ROLE notification_app LOGIN PASSWORD :'notification_password';
CREATE DATABASE notification_db OWNER notification_app;
REVOKE ALL ON DATABASE notification_db FROM PUBLIC;

CREATE ROLE saga_app LOGIN PASSWORD :'saga_password';
CREATE DATABASE saga_orchestrator OWNER saga_app;
REVOKE ALL ON DATABASE saga_orchestrator FROM PUBLIC;

CREATE ROLE recommendation_app LOGIN PASSWORD :'recommendation_password';
CREATE DATABASE recommendation_db OWNER recommendation_app;
REVOKE ALL ON DATABASE recommendation_db FROM PUBLIC;

REVOKE ALL ON DATABASE postgres FROM PUBLIC;
