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

variable "archive_backend" {
  type        = string
  description = "Log archive delivery backend: lambda (default for SCP-restricted accounts) or firehose"
  default     = "lambda"

  validation {
    condition     = contains(["lambda", "firehose"], var.archive_backend)
    error_message = "archive_backend must be either \"lambda\" or \"firehose\"."
  }
}

variable "log_group_names" {
  type        = map(string)
  description = "Map of PROD CloudWatch Log Group names keyed by service (frontend, user, product, order)"
}

variable "metric_namespace" {
  type        = string
  description = "CloudWatch custom metric namespace for log-derived metrics"
  default     = "NT548/LogMetrics"
}
