variable "project_name" {
  type        = string
  description = "Project prefix for resource naming"
  default     = "nt548"
}

variable "environment" {
  type        = string
  description = "Deployment environment name"
  default     = "prod"
}

variable "sns_topic_arn" {
  type        = string
  description = "SNS Topic ARN for centralized system alerts (nt548-system-alerts)"
}

variable "metric_namespace" {
  type        = string
  description = "CloudWatch custom metric namespace for log-derived metrics"
  default     = "NT548/LogMetrics"
}

variable "alb_arn_suffix" {
  type        = string
  description = "Shared ALB ARN suffix for CloudWatch metrics"
}

variable "blue_target_group_arn_suffixes" {
  type        = map(string)
  description = "Map of PROD Blue target group ARN suffixes keyed by service"
}

variable "green_target_group_arn_suffixes" {
  type        = map(string)
  description = "Map of PROD Green target group ARN suffixes keyed by service"
}

variable "cluster_name" {
  type        = string
  description = "ECS cluster name"
}

variable "ecs_service_names" {
  type        = map(string)
  description = "Map of PROD ECS service names keyed by service (frontend, user, product, order)"
}

variable "rds_instance_id" {
  type        = string
  description = "RDS DB instance identifier"
}

variable "log_archiver_lambda_name" {
  type        = string
  description = "Lambda function name for log archiver health widget"
  default     = "nt548-log-archiver"
}

variable "backend_log_group_names" {
  type        = list(string)
  description = "List of PROD backend CloudWatch Log Group names for Logs Insights widget"
}

variable "extra_alarm_arns" {
  type        = list(string)
  description = "Additional existing CloudWatch Alarm ARNs (e.g., CodeDeploy 5XX alarms) to include in Dashboard status widget"
  default     = []
}
