###############################################################################
# ElastiCache Redis 7 — Routemind Cache Module
###############################################################################

resource "aws_security_group" "redis" {
  name        = "${var.name_prefix}-redis-sg"
  description = "Allow Redis access from ECS tasks only"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Redis from ECS app tasks"
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = [var.app_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name_prefix}-redis-sg" }
}

resource "aws_elasticache_subnet_group" "routemind" {
  name        = "${var.name_prefix}-redis-subnet-group"
  description = "Redis subnet group (private subnets only)"
  subnet_ids  = var.private_subnet_ids
}

resource "aws_elasticache_parameter_group" "routemind" {
  name   = "${var.name_prefix}-redis7-params"
  family = "redis7"

  # Disable AOF persistence — we use Redis as a cache, not durable storage
  parameter {
    name  = "appendonly"
    value = "no"
  }

  # Evict least-recently-used keys when memory is full (allkeys-lru)
  parameter {
    name  = "maxmemory-policy"
    value = "allkeys-lru"
  }

  # Reserve 25% memory for replication buffer and client buffers
  parameter {
    name  = "maxmemory-percent"
    value = "75"
  }

  # Lazy expiration to avoid blocking on key deletion
  parameter {
    name  = "lazyfree-lazy-expire"
    value = "yes"
  }
}

resource "aws_elasticache_replication_group" "routemind" {
  replication_group_id = "${var.name_prefix}-redis"
  description          = "Routemind Redis 7 cache cluster (${var.environment})"

  engine               = "redis"
  engine_version       = "7.1"
  node_type            = var.redis_node_type
  num_cache_clusters   = var.num_cache_clusters
  port                 = 6379

  subnet_group_name  = aws_elasticache_subnet_group.routemind.name
  security_group_ids = [aws_security_group.redis.id]

  parameter_group_name = aws_elasticache_parameter_group.routemind.name

  # Multi-AZ failover for production
  automatic_failover_enabled = var.num_cache_clusters > 1
  multi_az_enabled           = var.num_cache_clusters > 1

  at_rest_encryption_enabled = true
  transit_encryption_enabled = true

  snapshot_retention_limit = 1
  snapshot_window          = "05:00-06:00"
  maintenance_window       = "sun:06:00-sun:07:00"

  apply_immediately = var.environment != "production"

  log_delivery_configuration {
    destination      = aws_cloudwatch_log_group.redis.name
    destination_type = "cloudwatch-logs"
    log_format       = "json"
    log_type         = "slow-log"
  }
}

resource "aws_cloudwatch_log_group" "redis" {
  name              = "/elasticache/${var.name_prefix}/redis/slow-log"
  retention_in_days = 7
}
