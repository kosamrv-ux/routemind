output "alb_dns_name" { value = aws_lb.routemind.dns_name }
output "alb_zone_id" { value = aws_lb.routemind.zone_id }
output "cluster_name" { value = aws_ecs_cluster.routemind.name }
output "backend_service_name" { value = aws_ecs_service.backend.name }
output "optimizer_service_name" { value = "${var.name_prefix}-optimizer" }
output "app_security_group_id" { value = aws_security_group.app.id }
output "ecr_backend_repository_url" { value = aws_ecr_repository.backend.repository_url }
output "ecr_optimizer_repository_url" { value = aws_ecr_repository.optimizer.repository_url }
