variable "cluster_name" {
  type        = string
  description = "ECS cluster name"
}

variable "codedeploy_service_role_arn" {
  type        = string
  description = "IAM role ARN for AWS CodeDeploy ECS"
}

variable "lambda_hook_role_arn" {
  type        = string
  description = "IAM role ARN for the CodeDeploy API validator Lambda"
}

variable "prod_listener_arn" {
  type        = string
  description = "Primary PROD ALB listener ARN (HTTPS 443 or HTTP 80)"
}

variable "test_listener_arn" {
  type        = string
  description = "ALB test listener ARN (HTTP 8080)"
}

variable "alb_dns_name" {
  type        = string
  description = "Shared ALB DNS name"
}

variable "alb_arn_suffix" {
  type        = string
  description = "Shared ALB ARN suffix for CloudWatch metrics"
}

variable "app_secret_arn" {
  type        = string
  description = "Secrets Manager ARN containing ADMIN_PASSWORD for API validation"
}

variable "blue_target_group_names" {
  type        = map(string)
  description = "Map of PROD Blue target group names keyed by service"
}

variable "green_target_group_names" {
  type        = map(string)
  description = "Map of PROD Green target group names keyed by service"
}

variable "blue_target_group_arn_suffixes" {
  type        = map(string)
  description = "Map of PROD Blue target group ARN suffixes keyed by service"
}

variable "green_target_group_arn_suffixes" {
  type        = map(string)
  description = "Map of PROD Green target group ARN suffixes keyed by service"
}

variable "ecs_service_names" {
  type        = map(string)
  description = "Map of PROD ECS service names keyed by service"
}

variable "alarm_actions" {
  type        = list(string)
  description = "Optional list of SNS topic ARNs notified when CodeDeploy 5XX alarms change state"
  default     = []
}
