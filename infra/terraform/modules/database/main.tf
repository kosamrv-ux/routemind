###############################################################################
# RDS PostgreSQL 15 with PostGIS — Routemind Database Module
###############################################################################

resource "aws_db_subnet_group" "routemind" {
  name        = "${var.name_prefix}-db-subnet-group"
  description = "Routemind RDS subnet group (private subnets only)"
  subnet_ids  = var.private_subnet_ids
}

resource "aws_security_group" "rds" {
  name        = "${var.name_prefix}-rds-sg"
  description = "Allow PostgreSQL access from ECS tasks only"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from ECS app tasks"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.app_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name_prefix}-rds-sg" }
}

resource "aws_db_parameter_group" "routemind" {
  name   = "${var.name_prefix}-pg15-params"
  family = "postgres15"

  # PostGIS extension whitelist
  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements,auto_explain"
  }

  # Log slow queries > 500 ms for performance analysis
  parameter {
    name  = "log_min_duration_statement"
    value = "500"
  }

  # Track query statistics
  parameter {
    name  = "pg_stat_statements.track"
    value = "all"
  }

  # Auto-explain plans for queries > 1 s
  parameter {
    name  = "auto_explain.log_min_duration"
    value = "1000"
  }

  parameter {
    name  = "auto_explain.log_analyze"
    value = "1"
  }

  # Connection pooling friendly: shorter idle timeout
  parameter {
    name  = "idle_in_transaction_session_timeout"
    value = "30000"
  }
}

resource "aws_db_instance" "routemind" {
  identifier = "${var.name_prefix}-postgres"

  engine         = "postgres"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = aws_kms_key.rds.arn

  db_name  = "routemind_${replace(var.environment, "-", "_")}"
  username = "routemind_app"
  # Password injected from Secrets Manager at provisioning time
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.routemind.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.routemind.name

  multi_az               = var.environment == "production"
  publicly_accessible    = false
  deletion_protection    = var.environment == "production"

  backup_retention_period   = var.db_backup_retention_days
  backup_window             = "03:00-04:00"
  maintenance_window        = "sun:04:00-sun:05:00"
  copy_tags_to_snapshot     = true
  final_snapshot_identifier = "${var.name_prefix}-final-snapshot"

  performance_insights_enabled          = true
  performance_insights_retention_period = 7
  monitoring_interval                   = 60
  monitoring_role_arn                   = aws_iam_role.rds_enhanced_monitoring.arn

  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
}

# Read replica in the DR region (production only)
resource "aws_db_instance" "routemind_replica" {
  count = var.environment == "production" ? 1 : 0

  identifier             = "${var.name_prefix}-postgres-replica"
  replicate_source_db    = aws_db_instance.routemind.arn
  instance_class         = var.db_instance_class
  publicly_accessible    = false
  skip_final_snapshot    = true
  storage_encrypted      = true
  apply_immediately      = false
  provider               = aws.dr
}

resource "aws_kms_key" "rds" {
  description             = "KMS key for Routemind RDS encryption (${var.environment})"
  deletion_window_in_days = 7
  enable_key_rotation     = true
}

resource "aws_kms_alias" "rds" {
  name          = "alias/${var.name_prefix}-rds"
  target_key_id = aws_kms_key.rds.key_id
}

resource "aws_iam_role" "rds_enhanced_monitoring" {
  name = "${var.name_prefix}-rds-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  role       = aws_iam_role.rds_enhanced_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# Store connection string in Secrets Manager for ECS task injection
resource "aws_secretsmanager_secret" "db_connection_string" {
  name        = "${var.name_prefix}/db/connection-string"
  description = "PostgreSQL connection string for Routemind backend"
  kms_key_id  = aws_kms_key.rds.arn

  recovery_window_in_days = var.environment == "production" ? 30 : 7
}

resource "aws_secretsmanager_secret_version" "db_connection_string" {
  secret_id = aws_secretsmanager_secret.db_connection_string.id
  secret_string = jsonencode({
    url = "ecto://routemind_app:MANAGED@${aws_db_instance.routemind.endpoint}/${aws_db_instance.routemind.db_name}"
  })
}
