variable "aws_region" {
  type        = string
  description = "AWS deployment region"
  default     = "ap-southeast-2"
}

variable "domain_name" {
  type        = string
  description = "Apex domain name in Route 53"
  default     = "devopsss.site"
}

variable "enable_custom_domain" {
  type        = bool
  description = "Provision ACM HTTPS certificate and Route 53 records for domain_name"
  default     = true
}

variable "project_name" {
  type        = string
  description = "Project name"
  default     = "NT548"
}

variable "availability_zones" {
  type        = list(string)
  description = "Two or more availability zones pinned during account bootstrap"

  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "availability_zones must contain at least two zones."
  }
}

variable "github_repository" {
  type        = string
  description = "GitHub Infrastructure repository (Owner/Repo)"
  default     = "Jonnysilverfang/NT548"
}

variable "github_app_repository" {
  type        = string
  description = "GitHub Application repository (Owner/Repo)"
  default     = "Kien-devops/NT548-APP"
}

variable "create_github_oidc_provider" {
  type        = bool
  description = "Create the GitHub Actions IAM OIDC provider in this AWS account"
  default     = true
}

variable "github_oidc_provider_arn" {
  type        = string
  description = "Existing GitHub Actions IAM OIDC provider ARN when create_github_oidc_provider is false"
  default     = ""
}
