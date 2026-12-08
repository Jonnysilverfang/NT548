variable "aws_region" {
  type        = string
  description = "AWS deployment region"
  default     = "ap-southeast-2"
}

variable "cluster_name" {
  type        = string
  description = "Shared ECS cluster name"
  default     = "nt548-cluster"
}

variable "dev_db_name" {
  type        = string
  description = "Dedicated DEV database name on shared RDS MySQL"
  default     = "nt548_dev"
}

variable "dev_cookie_value" {
  type        = string
  description = "Cookie header value used to route Shared ALB HTTP :80 traffic to DEV"
  default     = "nt548-test=true"
}

variable "app_image_tag" {
  type        = string
  description = "Baseline DEV ECR image tag"
  default     = "bootstrap"
}

variable "frontend_image_tag" {
  type        = string
  description = "Optional DEV frontend image tag override"
  default     = null
}

variable "user_image_tag" {
  type        = string
  description = "Optional DEV user image tag override"
  default     = null
}

variable "product_image_tag" {
  type        = string
  description = "Optional DEV product image tag override"
  default     = null
}

variable "order_image_tag" {
  type        = string
  description = "Optional DEV order image tag override"
  default     = null
}

variable "service_desired_count" {
  type        = number
  description = "Desired task count for each DEV ECS service; defaults to 0 because dev-pipeline scales 0->1->0"
  default     = 0

  validation {
    condition     = var.service_desired_count >= 0
    error_message = "service_desired_count must be zero or greater."
  }
}
