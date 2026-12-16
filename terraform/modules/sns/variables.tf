variable "approval_email" {
  type        = string
  description = "Email to receive PROD deployment manual approval notifications"
  default     = "admin@kiendev.site"
}

variable "topic_name" {
  type        = string
  description = "SNS Topic Name"
  default     = "nt548-prod-deployment-approval"
}

variable "kms_master_key_id" {
  type        = string
  description = "KMS key ID/alias for SNS topic encryption (set to null for CloudWatch Alarm topics since CloudWatch cannot access alias/aws/sns)"
  default     = "alias/aws/sns"
}
