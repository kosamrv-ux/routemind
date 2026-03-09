variable "environment" {
  description = "Deployment environment: staging or production"
  type        = string
  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be 'staging' or 'production'"
  }
}

variable "aws_region" {
  description = "Primary AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "dr_region" {
  description = "Disaster recovery AWS region for read replicas and failover"
  type        = string
  default     = "us-west-2"
}

# ── Networking ────────────────────────────────────────────────────────────────

variable "vpc_cidr" {
  description = "CIDR block for the Routemind VPC"
  type        = string
  default     = "10.10.0.0/16"
}

variable "availability_zones" {
  description = "List of AZs for multi-AZ deployments"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

# ── ECS Compute ───────────────────────────────────────────────────────────────

variable "backend_cpu" {
  description = "ECS task CPU units for the Phoenix backend (1024 = 1 vCPU)"
  type        = number
  default     = 1024
}

variable "backend_memory" {
  description = "ECS task memory in MiB for the Phoenix backend"
  type        = number
  default     = 2048
}

variable "backend_desired_count" {
  description = "Desired number of backend ECS task instances"
  type        = number
  default     = 2
}

variable "backend_min_count" {
  description = "Minimum backend task count for autoscaling"
  type        = number
  default     = 2
}

variable "backend_max_count" {
  description = "Maximum backend task count for autoscaling"
  type        = number
  default     = 10
}

variable "optimizer_cpu" {
  description = "ECS task CPU units for the Python optimizer service"
  type        = number
  default     = 2048
}

variable "optimizer_memory" {
  description = "ECS task memory in MiB for the optimizer (VRP solver is memory-intensive)"
  type        = number
  default     = 4096
}

variable "optimizer_desired_count" {
  description = "Desired number of optimizer ECS task instances"
  type        = number
  default     = 1
}

# ── RDS ───────────────────────────────────────────────────────────────────────

variable "db_instance_class" {
  description = "RDS instance class for PostgreSQL with PostGIS"
  type        = string
  default     = "db.t3.medium"
}

variable "db_allocated_storage" {
  description = "Initial RDS storage in GiB"
  type        = number
  default     = 100
}

variable "db_max_allocated_storage" {
  description = "Maximum RDS storage for autoscaling (GiB)"
  type        = number
  default     = 500
}

variable "db_backup_retention_days" {
  description = "RDS automated backup retention period in days"
  type        = number
  default     = 7
}

variable "db_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "15.6"
}

# ── ElastiCache ───────────────────────────────────────────────────────────────

variable "redis_node_type" {
  description = "ElastiCache Redis node type"
  type        = string
  default     = "cache.t3.medium"
}

variable "redis_num_cache_clusters" {
  description = "Number of Redis cache clusters (minimum 2 for Multi-AZ)"
  type        = number
  default     = 2
}

# ── ECR ───────────────────────────────────────────────────────────────────────

variable "ecr_image_tag" {
  description = "Docker image tag to deploy (typically the git SHA)"
  type        = string
  default     = "latest"
}

# ── Secrets ──────────────────────────────────────────────────────────────────

variable "guardian_secret_arn" {
  description = "ARN of the Secrets Manager secret containing the Guardian JWT signing key"
  type        = string
}

variable "db_password_arn" {
  description = "ARN of the Secrets Manager secret containing the RDS master password"
  type        = string
}

variable "sentry_dsn_arn" {
  description = "ARN of the Secrets Manager secret containing the Sentry DSN"
  type        = string
}
