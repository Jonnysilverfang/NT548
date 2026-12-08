variable "project_name" {
  type        = string
  description = "Project name"
  default     = "nt548"
}

variable "github_repository" {
  type        = string
  description = "GitHub Infrastructure repository (Owner/Repo)"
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
