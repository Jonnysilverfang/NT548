output "alb_dns_name" {
  description = "Shared ALB DNS name"
  value       = data.terraform_remote_state.shared.outputs.alb_dns_name
}

output "dev_cookie_header" {
  description = "Cookie header to route Shared ALB traffic to DEV"
  value       = "Cookie: ${var.dev_cookie_value}"
}

output "dev_db_name" {
  description = "Dedicated DEV database name on shared RDS MySQL"
  value       = var.dev_db_name
}

output "gha_dev_role_arn" {
  description = "GitHub Actions OIDC IAM Role ARN for DEV pipeline"
  value       = data.terraform_remote_state.shared.outputs.gha_dev_role_arn
}

output "frontend_service_name" {
  value = aws_ecs_service.dev_frontend.name
}

output "user_service_name" {
  value = aws_ecs_service.dev_user.name
}

output "product_service_name" {
  value = aws_ecs_service.dev_product.name
}

output "order_service_name" {
  value = aws_ecs_service.dev_order.name
}
