data "aws_caller_identity" "current" {}

# S3 Bucket for CodePipeline Artifacts
resource "aws_s3_bucket" "artifacts" {
  # checkov:skip=CKV_AWS_18: "Access logging not required for CI/CD artifacts bucket"
  # checkov:skip=CKV_AWS_144: "Cross-region replication not required for CI/CD artifacts bucket"
  # checkov:skip=CKV_AWS_145: "AES256 encryption is sufficient for CI/CD artifacts bucket"
  # checkov:skip=CKV2_AWS_62: "S3 event notifications not required for artifacts bucket"
  # checkov:skip=CKV2_AWS_61: "Lifecycle configuration not required for ephemeral artifact bucket"
  bucket        = "nt548-artifacts-${data.aws_caller_identity.current.account_id}"
  force_destroy = false

  tags = {
    Name        = "nt548-pipeline-artifacts"
    Environment = "shared"
    Project     = var.project_name
  }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 1. VPC Module
module "vpc" {
  source             = "../../modules/vpc"
  project_name       = var.project_name
  availability_zones = var.availability_zones
}

# RDS MySQL is private and accepts traffic only from ECS task security groups.
module "rds" {
  source                = "../../modules/rds"
  project_name          = var.project_name
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = module.vpc.public_subnet_ids
  ecs_security_group_id = module.vpc.ecs_tasks_security_group_id
}

# Route 53 Hosted Zone & ACM Certificate (when custom domain is enabled)
data "aws_route53_zone" "main" {
  count        = var.enable_custom_domain ? 1 : 0
  name         = var.domain_name
  private_zone = false
}

module "acm" {
  count           = var.enable_custom_domain ? 1 : 0
  source          = "../../modules/acm"
  domain_name     = var.domain_name
  route53_zone_id = data.aws_route53_zone.main[0].zone_id
}

# 2. ALB Module (Shared ALB, HTTP:80, HTTPS:443, Test:8080, PROD Blue/Green TGs)
module "alb" {
  source            = "../../modules/alb"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  security_group_id = module.vpc.alb_security_group_id
  enable_https      = var.enable_custom_domain
  certificate_arn   = var.enable_custom_domain ? module.acm[0].certificate_arn : null
  project_name      = var.project_name
}

module "route53" {
  count           = var.enable_custom_domain ? 1 : 0
  source          = "../../modules/route53"
  domain_name     = var.domain_name
  route53_zone_id = data.aws_route53_zone.main[0].zone_id
  alb_dns_name    = module.alb.alb_dns_name
  alb_zone_id     = module.alb.alb_zone_id
}

# 3. ECR Module (4 DEV + 4 PROD ECR Repositories)
module "ecr" {
  source = "../../modules/ecr"
}

# 4. IAM Module (Least-privilege ECS & GitHub Actions OIDC roles)
module "iam" {
  source                      = "../../modules/iam"
  project_name                = var.project_name
  github_repository           = var.github_repository
  github_app_repository       = var.github_app_repository
  create_github_oidc_provider = var.create_github_oidc_provider
  github_oidc_provider_arn    = var.github_oidc_provider_arn
}
