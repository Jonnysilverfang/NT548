output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = data.terraform_remote_state.shared.outputs.alb_dns_name
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = data.terraform_remote_state.shared.outputs.alb_arn
}

output "alb_zone_id" {
  description = "Canonical hosted zone ID of the ALB"
  value       = data.terraform_remote_state.shared.outputs.alb_zone_id
}

output "alb_listener_arn" {
  description = "ARN of the ALB listener (HTTP 80)"
  value       = data.terraform_remote_state.shared.outputs.alb_listener_arn
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = module.ecs.cluster_name
}

output "frontend_service_name" {
  description = "Name of PROD frontend ECS service"
  value       = module.ecs.frontend_service_name
}

output "user_service_name" {
  description = "Name of PROD user ECS service"
  value       = module.ecs.user_service_name
}

output "product_service_name" {
  description = "Name of PROD product ECS service"
  value       = module.ecs.product_service_name
}

output "order_service_name" {
  description = "Name of PROD order ECS service"
  value       = module.ecs.order_service_name
}

output "infra_approval_topic_arn" {
  description = "SNS Topic ARN for Infrastructure Approval"
  value       = module.sns_infra.topic_arn
}

output "prod_approval_topic_arn" {
  description = "SNS Topic ARN for Application Deployment Approval"
  value       = module.sns_app.topic_arn
}

output "gha_prod_infra_role_arn" {
  description = "GitHub Actions OIDC IAM Role ARN for Infrastructure pipeline"
  value       = data.terraform_remote_state.shared.outputs.gha_prod_infra_role_arn
}

output "gha_prod_app_role_arn" {
  description = "GitHub Actions OIDC IAM Role ARN for PROD Application pipeline"
  value       = data.terraform_remote_state.shared.outputs.gha_prod_app_role_arn
}

output "log_archive_bucket_name" {
  description = "S3 bucket name for compressed PROD log archives"
  value       = module.log_pipeline.log_archive_bucket_name
}

output "log_archiver_lambda_name" {
  description = "Lambda function name archiving CloudWatch Logs to S3"
  value       = module.log_pipeline.log_archiver_lambda_name
}

output "system_alerts_topic_arn" {
  description = "SNS Topic ARN for centralized system alerts"
  value       = module.monitoring.system_alerts_topic_arn
}

output "observability_dashboard_name" {
  description = "CloudWatch Observability Dashboard name"
  value       = module.monitoring.dashboard_name
}

output "observability_dashboard_url" {
  description = "AWS Console URL for the CloudWatch Observability Dashboard"
  value       = module.monitoring.dashboard_url
}
