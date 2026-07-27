output "alb_dns_name" {
  description = "Public URL of the application load balancer"
  value       = module.ecs.alb_dns_name
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = module.ecs.ecs_cluster_name
}

output "db_endpoint" {
  description = "Database connection endpoint"
  value       = module.rds.db_endpoint
}