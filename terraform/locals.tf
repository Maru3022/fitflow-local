# ============================================================================
# FitFlow Infrastructure — Local Values
# ============================================================================

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  # ---------------------------------------------------------------------------
  # Environment classification
  # ---------------------------------------------------------------------------
  is_local = var.environment == "dev"
  is_cloud = var.environment == "staging" || var.environment == "prod"

  # ---------------------------------------------------------------------------
  # PostgreSQL
  # ---------------------------------------------------------------------------
  postgres = {
    enabled        = var.postgres.enabled
    engine         = var.postgres.engine
    version        = var.postgres.version
    admin_user     = var.postgres.admin_user
    admin_password = var.postgres_admin_password
    database       = var.postgres.database
    port           = var.postgres.port
    storage_gb     = var.postgres.storage_gb
    local          = var.postgres.local
    host           = var.postgres.local ? "postgres" : aws_db_instance.fitflow[0].endpoint
    region         = var.postgres.region
  }

  # ---------------------------------------------------------------------------
  # Redis
  # ---------------------------------------------------------------------------
  redis = {
    enabled = var.redis.enabled
    version = var.redis.version
    port    = var.redis.port
    local   = var.redis.local
    host    = var.redis.local ? "redis" : aws_elasticache_replication_group.fitflow[0].primary_address
    region  = var.redis.region
  }

  # ---------------------------------------------------------------------------
  # Kafka
  # ---------------------------------------------------------------------------
  kafka = {
    enabled = var.kafka.enabled
    version = var.kafka.version
    port    = var.kafka.port
    local   = var.kafka.local
    host    = var.kafka.local ? "kafka" : aws_msk_cluster.fitflow[0].bootstrap_brokers
    region  = var.kafka.region
  }

  # ---------------------------------------------------------------------------
  # Elasticsearch
  # ---------------------------------------------------------------------------
  elasticsearch = {
    enabled      = var.elasticsearch.enabled
    version      = var.elasticsearch.version
    port         = var.elasticsearch.port
    storage_gb   = var.elasticsearch.storage_gb
    java_heap_mb = var.elasticsearch.java_heap_mb
    local        = var.elasticsearch.local
    host         = var.elasticsearch.local ? "elasticsearch" : aws_opensearch_domain.fitflow[0].endpoint
    region       = var.elasticsearch.region
    security     = var.elasticsearch.security
  }

  # ---------------------------------------------------------------------------
  # Tracing
  # ---------------------------------------------------------------------------
  tracing = {
    enabled      = var.tracing.enabled
    local_engine = var.tracing.local_engine
    local_port   = var.tracing.local_port
    cloud_engine = var.tracing.cloud_engine
    cloud_port   = var.tracing.cloud_port
    local        = var.tracing.local
    host         = var.tracing.local ? "zipkin" : "jaeger-query.fitflow-${var.environment}.local"
    region       = var.tracing.region
  }

  # ---------------------------------------------------------------------------
  # Common labels
  # ---------------------------------------------------------------------------
  common_labels = {
    project     = var.project_name
    environment = var.environment
    managed_by  = "terraform"
  }
}
