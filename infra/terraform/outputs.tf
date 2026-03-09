output "vpc_id" {
  description = "ID of the Routemind VPC"
  value       = module.networking.vpc_id
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer (point your CNAME here)"
  value       = module.compute.alb_dns_name
}

output "alb_zone_id" {
  description = "Route53 zone ID for the ALB (used in Route53 alias records)"
  value       = module.compute.alb_zone_id
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = module.compute.cluster_name
}

output "backend_service_name" {
  description = "ECS service name for the Phoenix backend"
  value       = module.compute.backend_service_name
}

output "optimizer_service_name" {
  description = "ECS service name for the Python optimizer"
  value       = module.compute.optimizer_service_name
}

output "rds_endpoint" {
  description = "RDS writer endpoint (do not expose publicly)"
  value       = module.database.writer_endpoint
  sensitive   = true
}

output "rds_reader_endpoint" {
  description = "RDS reader endpoint for read replicas"
  value       = module.database.reader_endpoint
  sensitive   = true
}

output "redis_primary_endpoint" {
  description = "ElastiCache Redis primary endpoint"
  value       = module.cache.redis_primary_endpoint
  sensitive   = true
}

output "gps_ingest_queue_url" {
  description = "SQS URL for GPS event ingestion"
  value       = aws_sqs_queue.gps_ingest.url
}

output "gps_ingest_dlq_url" {
  description = "SQS URL for GPS ingest dead-letter queue"
  value       = aws_sqs_queue.gps_ingest_dlq.url
}

output "ecr_backend_repository_url" {
  description = "ECR repository URL for the Phoenix backend Docker image"
  value       = module.compute.ecr_backend_repository_url
}

output "ecr_optimizer_repository_url" {
  description = "ECR repository URL for the Python optimizer Docker image"
  value       = module.compute.ecr_optimizer_repository_url
}
