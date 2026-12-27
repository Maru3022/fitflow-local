# ============================================================================
# FitFlow Infrastructure — Variables
# ============================================================================

# ---------------------------------------------------------------------------
# Shared
# ---------------------------------------------------------------------------
variable "environment" {
  description = "Environment name: dev, staging, or prod"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "project_name" {
  description = "Project name used as prefix for all resources"
  type        = string
  default     = "fitflow"
}

# ---------------------------------------------------------------------------
# Kubernetes (local / Kind)
# ---------------------------------------------------------------------------
variable "kubeconfig" {
  description = "Path to kubeconfig for the local cluster"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Kubernetes context for the local cluster"
  type        = string
  default     = "kind-fitflow-completion"
}

variable "namespace" {
  description = "Kubernetes namespace for FitFlow"
  type        = string
  default     = "fitflow"
}

# ---------------------------------------------------------------------------
# PostgreSQL
# ---------------------------------------------------------------------------
variable "postgres" {
  description = "PostgreSQL configuration"
  type = object({
    enabled    = bool
    engine     = string
    version    = string
    admin_user = string
    database   = string
    port       = number
    storage_gb = number
    local      = bool
    host       = string
    region     = string
  })
  default = {
    enabled    = true
    engine     = "postgres"
    version    = "16"
    admin_user = "fitflow"
    database   = "postgres"
    port       = 5432
    storage_gb = 10
    local      = true
    host       = "localhost"
    region     = "local"
  }
}

variable "postgres_admin_password" {
  description = "PostgreSQL admin password, supplied out of band through TF_VAR_postgres_admin_password or a protected tfvars file."
  type        = string
  sensitive   = true
  nullable    = false

  validation {
    condition     = length(var.postgres_admin_password) >= 32 && trimspace(var.postgres_admin_password) == var.postgres_admin_password
    error_message = "PostgreSQL admin password must contain at least 32 characters and no leading or trailing whitespace."
  }
}

# ---------------------------------------------------------------------------
# Redis
# ---------------------------------------------------------------------------
variable "redis" {
  description = "Redis configuration"
  type = object({
    enabled = bool
    version = string
    port    = number
    local   = bool
    host    = string
    region  = string
  })
  default = {
    enabled = true
    version = "7"
    port    = 6379
    local   = true
    host    = "localhost"
    region  = "local"
  }
}

# ---------------------------------------------------------------------------
# Kafka
# ---------------------------------------------------------------------------
variable "kafka" {
  description = "Kafka configuration"
  type = object({
    enabled = bool
    version = string
    port    = number
    local   = bool
    host    = string
    region  = string
  })
  default = {
    enabled = true
    version = "3.9.1"
    port    = 9092
    local   = true
    host    = "localhost"
    region  = "local"
  }
}

# ---------------------------------------------------------------------------
# Elasticsearch
# ---------------------------------------------------------------------------
variable "elasticsearch" {
  description = "Elasticsearch configuration"
  type = object({
    enabled      = bool
    version      = string
    port         = number
    storage_gb   = number
    java_heap_mb = number
    local        = bool
    host         = string
    region       = string
    security     = bool
  })
  default = {
    enabled      = true
    version      = "8.12.0"
    port         = 9200
    storage_gb   = 10
    java_heap_mb = 512
    local        = true
    host         = "localhost"
    region       = "local"
    security     = false
  }
}

# ---------------------------------------------------------------------------
# Tracing (Zipkin local / Jaeger cloud)
# ---------------------------------------------------------------------------
variable "tracing" {
  description = "Distributed tracing configuration"
  type = object({
    enabled      = bool
    local_engine = string
    local_port   = number
    cloud_engine = string
    cloud_port   = number
    local        = bool
    host         = string
    region       = string
  })
  default = {
    enabled      = true
    local_engine = "zipkin"
    local_port   = 9411
    cloud_engine = "jaeger"
    cloud_port   = 16686
    local        = true
    host         = "localhost"
    region       = "local"
  }
}

# ---------------------------------------------------------------------------
# AWS (staging / prod only)
# ---------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region for managed services"
  type        = string
  default     = "us-east-1"
}

variable "aws_vpc_cidr" {
  description = "VPC CIDR block for staging/prod"
  type        = string
  default     = "10.0.0.0/16"
}

variable "aws_subnet_cidrs" {
  description = "Subnet CIDR blocks for staging/prod"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.medium"
}

variable "redis_instance_class" {
  description = "ElastiCache instance class"
  type        = string
  default     = "cache.t3.micro"
}
