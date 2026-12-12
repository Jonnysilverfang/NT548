output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "alb_security_group_id" {
  value = module.vpc.alb_security_group_id
}

output "ecs_tasks_security_group_id" {
  value = module.vpc.ecs_tasks_security_group_id
}

output "alb_arn" {
  value = module.alb.alb_arn
}

output "alb_arn_suffix" {
  value = module.alb.alb_arn_suffix
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "alb_zone_id" {
  value = module.alb.alb_zone_id
}

output "alb_listener_arn" {
  value = module.alb.alb_listener_arn
}

output "http_listener_arn" {
  value = module.alb.http_listener_arn
}

output "https_listener_arn" {
  value = module.alb.https_listener_arn
}

output "prod_listener_arn" {
  value = module.alb.prod_listener_arn
}

output "test_listener_arn" {
  value = module.alb.test_listener_arn
}

output "prod_target_groups" {
  value = module.alb.prod_target_groups
}

output "prod_target_group_names" {
  value = module.alb.prod_target_group_names
}

output "prod_green_target_groups" {
  value = module.alb.prod_green_target_groups
}

output "prod_green_target_group_names" {
  value = module.alb.prod_green_target_group_names
}

output "prod_target_group_arn_suffixes" {
  value = module.alb.prod_target_group_arn_suffixes
}

output "prod_green_target_group_arn_suffixes" {
  value = module.alb.prod_green_target_group_arn_suffixes
}

output "domain_name" {
  value = var.domain_name
}

output "enable_custom_domain" {
  value = var.enable_custom_domain
}

output "dev_repository_urls" {
  value = module.ecr.dev_repository_urls
}

output "prod_repository_urls" {
  value = module.ecr.prod_repository_urls
}

output "artifact_bucket_name" {
  value = aws_s3_bucket.artifacts.id
}

output "ecs_task_execution_role_arn" {
  value = module.iam.ecs_task_execution_role_arn
}

output "ecs_task_role_arn" {
  value = module.iam.ecs_task_role_arn
}

output "github_oidc_provider_arn" {
  value = module.iam.github_oidc_provider_arn
}

output "gha_dev_role_arn" {
  value = module.iam.gha_dev_role_arn
}

output "gha_prod_app_role_arn" {
  value = module.iam.gha_prod_app_role_arn
}

output "gha_prod_infra_role_arn" {
  value = module.iam.gha_prod_infra_role_arn
}

output "codedeploy_service_role_arn" {
  value = module.iam.codedeploy_service_role_arn
}

output "codedeploy_hook_lambda_role_arn" {
  value = module.iam.codedeploy_hook_lambda_role_arn
}
output "rds_instance_id" {
  description = "RDS MySQL DB instance identifier"
  value       = module.rds.instance_id
}

output "rds_endpoint" {
  description = "Private RDS MySQL endpoint"
  value       = module.rds.endpoint
}

output "rds_port" {
  description = "RDS MySQL port"
  value       = module.rds.port
}

output "rds_database_name" {
  description = "RDS initial database name"
  value       = module.rds.database_name
}

output "rds_credentials_secret_arn" {
  description = "Secrets Manager ARN for RDS credentials"
  value       = module.rds.credentials_secret_arn
}
