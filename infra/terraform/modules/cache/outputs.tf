output "redis_primary_endpoint" {
  value = aws_elasticache_replication_group.routemind.primary_endpoint_address
}

output "redis_reader_endpoint" {
  value = aws_elasticache_replication_group.routemind.reader_endpoint_address
}

output "redis_security_group_id" {
  value = aws_security_group.redis.id
}
