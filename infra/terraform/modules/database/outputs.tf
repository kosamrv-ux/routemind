output "writer_endpoint" {
  value = aws_db_instance.routemind.endpoint
}

output "reader_endpoint" {
  value = try(aws_db_instance.routemind_replica[0].endpoint, aws_db_instance.routemind.endpoint)
}

output "connection_string_arn" {
  value = aws_secretsmanager_secret.db_connection_string.arn
}

output "db_security_group_id" {
  value = aws_security_group.rds.id
}
