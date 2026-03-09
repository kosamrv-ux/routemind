###############################################################################
# Routemind — Root Terraform Configuration
#
# Composes the networking, compute, database, and cache modules for a full
# Routemind deployment. The same root module is used for staging and production;
# environment-specific values are provided via tfvars in environments/.
###############################################################################

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  name_prefix = "routemind-${var.environment}"
}

# ── Networking ────────────────────────────────────────────────────────────────

module "networking" {
  source = "./modules/networking"

  name_prefix        = local.name_prefix
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  environment        = var.environment
}

# ── Database (RDS PostgreSQL 15 + PostGIS) ────────────────────────────────────

module "database" {
  source = "./modules/database"

  name_prefix             = local.name_prefix
  environment             = var.environment
  vpc_id                  = module.networking.vpc_id
  private_subnet_ids      = module.networking.private_subnet_ids
  app_security_group_id   = module.compute.app_security_group_id
  db_instance_class       = var.db_instance_class
  db_allocated_storage    = var.db_allocated_storage
  db_max_allocated_storage = var.db_max_allocated_storage
  db_engine_version       = var.db_engine_version
  db_backup_retention_days = var.db_backup_retention_days
  db_password_arn         = var.db_password_arn
  dr_region               = var.dr_region
}

# ── ElastiCache (Redis 7 cluster mode) ───────────────────────────────────────

module "cache" {
  source = "./modules/cache"

  name_prefix           = local.name_prefix
  environment           = var.environment
  vpc_id                = module.networking.vpc_id
  private_subnet_ids    = module.networking.private_subnet_ids
  app_security_group_id = module.compute.app_security_group_id
  redis_node_type       = var.redis_node_type
  num_cache_clusters    = var.redis_num_cache_clusters
}

# ── ECS Compute ───────────────────────────────────────────────────────────────

module "compute" {
  source = "./modules/compute"

  name_prefix                 = local.name_prefix
  environment                 = var.environment
  account_id                  = local.account_id
  aws_region                  = var.aws_region
  vpc_id                      = module.networking.vpc_id
  public_subnet_ids           = module.networking.public_subnet_ids
  private_subnet_ids          = module.networking.private_subnet_ids
  backend_cpu                 = var.backend_cpu
  backend_memory              = var.backend_memory
  backend_desired_count       = var.backend_desired_count
  backend_min_count           = var.backend_min_count
  backend_max_count           = var.backend_max_count
  optimizer_cpu               = var.optimizer_cpu
  optimizer_memory            = var.optimizer_memory
  optimizer_desired_count     = var.optimizer_desired_count
  ecr_image_tag               = var.ecr_image_tag
  database_url_secret_arn     = module.database.connection_string_arn
  redis_url                   = module.cache.redis_primary_endpoint
  guardian_secret_arn         = var.guardian_secret_arn
  sentry_dsn_arn              = var.sentry_dsn_arn
}

# ── SQS (GPS ingest dead-letter queue) ───────────────────────────────────────

resource "aws_sqs_queue" "gps_ingest_dlq" {
  name                       = "${local.name_prefix}-gps-ingest-dlq"
  message_retention_seconds  = 14 * 24 * 60 * 60  # 14 days
  visibility_timeout_seconds = 300

  tags = {
    Purpose = "Dead letter queue for GPS ingest failures"
  }
}

resource "aws_sqs_queue" "gps_ingest" {
  name                       = "${local.name_prefix}-gps-ingest"
  visibility_timeout_seconds = 30
  message_retention_seconds  = 4 * 24 * 60 * 60  # 4 days

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.gps_ingest_dlq.arn
    maxReceiveCount     = 3
  })

  tags = {
    Purpose = "GPS event ingestion queue"
  }
}

# ── EventBridge (route lifecycle events) ─────────────────────────────────────

resource "aws_cloudwatch_event_bus" "routemind" {
  name = "${local.name_prefix}-events"
}

resource "aws_cloudwatch_event_rule" "route_completed" {
  name           = "${local.name_prefix}-route-completed"
  event_bus_name = aws_cloudwatch_event_bus.routemind.name
  description    = "Triggers analytics cache invalidation when a route completes"

  event_pattern = jsonencode({
    source      = ["routemind.api"]
    detail-type = ["RouteCompleted"]
  })
}
