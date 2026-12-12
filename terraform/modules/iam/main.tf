data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# 1. ECS Task Execution Role
resource "aws_iam_role" "ecs_task_execution" {
  name = "nt548-ecs-task-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_managed" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "ecs_task_execution_secrets" {
  name = "nt548-ecs-task-execution-secrets"
  role = aws_iam_role.ecs_task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "secretsmanager:GetSecretValue"
      Resource = [
        "arn:aws:secretsmanager:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:secret:nt548/app-secrets-*",
        "arn:aws:secretsmanager:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:secret:rds!*"
      ]
    }]
  })
}

# 2. ECS Task Role
resource "aws_iam_role" "ecs_task" {
  name = "nt548-ecs-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy" "ecs_task_observability" {
  name = "nt548-ecs-task-observability"
  role = aws_iam_role.ecs_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "xray:PutTraceSegments",
        "xray:PutTelemetryRecords",
        "xray:GetSamplingRules",
        "xray:GetSamplingTargets",
        "xray:GetSamplingStatisticSummaries"
      ]
      Resource = "*"
      }, {
      Effect = "Allow"
      Action = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:DescribeLogStreams",
        "logs:PutLogEvents"
      ]
      Resource = [
        "arn:aws:logs:*:*:log-group:/metrics/NT548/Application",
        "arn:aws:logs:*:*:log-group:/metrics/NT548/Application:*"
      ]
    }]
  })
}

# 3. GitHub Actions OIDC Provider
resource "aws_iam_openid_connect_provider" "github_actions" {
  count = var.create_github_oidc_provider ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]

  tags = {
    Name    = "${var.project_name}-github-oidc"
    Project = "NT548"
  }
}

locals {
  github_oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github_actions[0].arn : var.github_oidc_provider_arn
  infra_owner              = split("/", var.github_repository)[0]
  infra_repo               = split("/", var.github_repository)[1]
  app_owner                = split("/", var.github_app_repository)[0]
  app_repo                 = split("/", var.github_app_repository)[1]
}

# 4. GitHub Actions DEV Role (NT548-APP:dev)
resource "aws_iam_role" "gha_dev" {
  name = "nt548-gha-dev-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_app_repository}:ref:refs/heads/dev",
            "repo:${var.github_app_repository}:environment:dev",
            "repo:${local.app_owner}@*/${local.app_repo}@*:ref:refs/heads/dev",
            "repo:${local.app_owner}@*/${local.app_repo}@*:environment:dev"
          ]
        }
      }
    }]
  })
}

resource "aws_iam_policy" "gha_dev_policy" {
  # checkov:skip=CKV_AWS_288: "GitHub Actions DEV role requires ECR, ECS, and ALB describe permissions across services"
  # checkov:skip=CKV_AWS_289: "GitHub Actions DEV role requires ECS service update and task registration permissions"
  # checkov:skip=CKV_AWS_290: "GitHub Actions DEV role requires write access to ECR and ECS task definitions"
  # checkov:skip=CKV_AWS_355: "Resource wildcards required for ECR auth token and dynamic ECS task definitions"
  name        = "nt548-gha-dev-policy"
  description = "Policy for GitHub Actions DEV CI/CD pipeline"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeRepositories",
          "ecr:DescribeImages",
          "ecr:DescribeImageScanFindings",
          "ecr:ListImages"
        ]
        Resource = "arn:aws:ecr:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:repository/nt548-dev-*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecs:DescribeServices",
          "ecs:DescribeTaskDefinition",
          "ecs:RegisterTaskDefinition",
          "ecs:UpdateService",
          "ecs:ListTasks",
          "ecs:DescribeTasks"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "elasticloadbalancing:DescribeLoadBalancers",
          "elasticloadbalancing:DescribeTargetHealth"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          aws_iam_role.ecs_task_execution.arn,
          aws_iam_role.ecs_task.arn
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "gha_dev_attach" {
  role       = aws_iam_role.gha_dev.name
  policy_arn = aws_iam_policy.gha_dev_policy.arn
}

# 5. GitHub Actions PROD App Role (NT548-APP:main)
resource "aws_iam_role" "gha_prod_app" {
  name = "nt548-gha-prod-app-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_app_repository}:ref:refs/heads/main",
            "repo:${var.github_app_repository}:environment:prod-app",
            "repo:${local.app_owner}@*/${local.app_repo}@*:ref:refs/heads/main",
            "repo:${local.app_owner}@*/${local.app_repo}@*:environment:prod-app"
          ]
        }
      }
    }]
  })
}

resource "aws_iam_policy" "gha_prod_app_policy" {
  # checkov:skip=CKV_AWS_288: "GitHub Actions PROD app role requires ECR, ECS, and SNS permissions"
  # checkov:skip=CKV_AWS_289: "GitHub Actions PROD app role requires ECS service update and task registration permissions"
  # checkov:skip=CKV_AWS_290: "GitHub Actions PROD app role requires write access to PROD ECR and ECS task definitions"
  # checkov:skip=CKV_AWS_355: "Resource wildcards required for ECR auth token, SNS topic lookup, and ECS task definitions"
  name        = "nt548-gha-prod-app-policy"
  description = "Policy for GitHub Actions PROD application CI/CD pipeline"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeRepositories",
          "ecr:DescribeImages",
          "ecr:DescribeImageScanFindings",
          "ecr:ListImages"
        ]
        Resource = "arn:aws:ecr:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:repository/nt548-prod-*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecs:DescribeServices",
          "ecs:DescribeTaskDefinition",
          "ecs:RegisterTaskDefinition",
          "ecs:UpdateService",
          "ecs:ListTasks",
          "ecs:DescribeTasks"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:ListTopics"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "codedeploy:CreateDeployment",
          "codedeploy:GetDeployment",
          "codedeploy:GetDeploymentConfig",
          "codedeploy:GetDeploymentGroup",
          "codedeploy:GetApplication",
          "codedeploy:RegisterApplicationRevision",
          "codedeploy:StopDeployment",
          "cloudwatch:DescribeAlarms"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = "arn:aws:sns:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:nt548-prod-deployment-approval"
      },
      {
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          aws_iam_role.ecs_task_execution.arn,
          aws_iam_role.ecs_task.arn
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "gha_prod_app_attach" {
  role       = aws_iam_role.gha_prod_app.name
  policy_arn = aws_iam_policy.gha_prod_app_policy.arn
}

# 6. GitHub Actions PROD Infra Role (NT548:main)
resource "aws_iam_role" "gha_prod_infra" {
  name = "nt548-gha-prod-infra-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.github_oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_repository}:ref:refs/heads/main",
            "repo:${var.github_repository}:environment:prod-infra",
            "repo:${local.infra_owner}@*/${local.infra_repo}@*:ref:refs/heads/main",
            "repo:${local.infra_owner}@*/${local.infra_repo}@*:environment:prod-infra"
          ]
        }
      }
    }]
  })
}

resource "aws_iam_policy" "gha_prod_infra_policy" {
  # checkov:skip=CKV_AWS_286: "Terraform CI/CD role requires iam:PassRole scoped to NT548 ECS, CodeDeploy, and Lambda roles"
  # checkov:skip=CKV_AWS_287: "Terraform plan/apply must read managed IAM role policies"
  # checkov:skip=CKV_AWS_288: "Terraform CI/CD role requires multi-service access across DEV and PROD environments"
  # checkov:skip=CKV_AWS_289: "Terraform CI/CD role requires ECS, ELBv2, and SNS management permissions"
  # checkov:skip=CKV_AWS_290: "Terraform CI/CD role requires write access to state bucket, ECS, ELBv2, and CloudWatch Logs"
  # checkov:skip=CKV_AWS_355: "Resource wildcards required for Terraform state inspection and dynamic ECS/ELBv2 resources"
  name        = "nt548-gha-prod-infra-policy"
  description = "Policy for GitHub Actions Terraform plan and apply across DEV and PROD"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogGroups",
          "logs:ListTagsForResource",
          "logs:PutRetentionPolicy",
          "logs:TagResource",
          "logs:DeleteLogGroup",
          "logs:PutMetricFilter",
          "logs:DescribeMetricFilters",
          "logs:DeleteMetricFilter",
          "logs:PutSubscriptionFilter",
          "logs:DescribeSubscriptionFilters",
          "logs:DeleteSubscriptionFilter"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
          "s3:GetBucketAcl",
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning"
        ]
        Resource = [
          "arn:aws:s3:::nt548-terraform-state-${data.aws_caller_identity.current.account_id}",
          "arn:aws:s3:::nt548-terraform-state-${data.aws_caller_identity.current.account_id}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:CreateBucket",
          "s3:DeleteBucket",
          "s3:ListBucket",
          "s3:Get*",
          "s3:PutBucketVersioning",
          "s3:PutEncryptionConfiguration",
          "s3:PutBucketPublicAccessBlock",
          "s3:PutBucketPolicy",
          "s3:DeleteBucketPolicy",
          "s3:PutLifecycleConfiguration",
          "s3:PutBucketTagging"
        ]
        Resource = [
          "arn:aws:s3:::nt548-logs-archive-${data.aws_caller_identity.current.account_id}",
          "arn:aws:s3:::nt548-logs-archive-${data.aws_caller_identity.current.account_id}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:Describe*",
          "ecr:List*"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "ecs:*"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "elasticloadbalancing:*"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "ec2:Describe*"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "rds:Describe*",
          "rds:ListTagsForResource"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:*"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "codedeploy:*"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "lambda:*"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "cloudwatch:*"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListRolePolicies",
          "iam:ListAttachedRolePolicies",
          "iam:GetOpenIDConnectProvider"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "iam:CreateRole",
          "iam:DeleteRole",
          "iam:PutRolePolicy",
          "iam:DeleteRolePolicy",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:PassRole"
        ]
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/nt548-log-archiver-role"
      },
      {
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          aws_iam_role.ecs_task_execution.arn,
          aws_iam_role.ecs_task.arn,
          aws_iam_role.codedeploy_service.arn,
          aws_iam_role.codedeploy_hook_lambda.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetResourcePolicy"
        ]
        Resource = [
          "arn:aws:secretsmanager:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:secret:nt548/app-secrets-*",
          "arn:aws:secretsmanager:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:secret:rds!*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "gha_prod_infra_attach" {
  role       = aws_iam_role.gha_prod_infra.name
  policy_arn = aws_iam_policy.gha_prod_infra_policy.arn
}

# 7. CodeDeploy Service Role for ECS Blue/Green
resource "aws_iam_role" "codedeploy_service" {
  name = "nt548-codedeploy-service-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "codedeploy.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "codedeploy_service_managed" {
  role       = aws_iam_role.codedeploy_service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSCodeDeployRoleForECS"
}

# 8. Lambda Role for CodeDeploy AfterAllowTestTraffic API Validator Hook
resource "aws_iam_role" "codedeploy_hook_lambda" {
  name = "nt548-codedeploy-hook-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_policy" "codedeploy_hook_lambda_policy" {
  # checkov:skip=CKV_AWS_355: "CodeDeploy PutLifecycleEventHookExecutionStatus and GetDeployment require wildcard resource"
  name        = "nt548-codedeploy-hook-lambda-policy"
  description = "Least-privilege permissions for CodeDeploy AfterAllowTestTraffic API validator Lambda"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/nt548-codedeploy-api-validator:*"
      },
      {
        Effect = "Allow"
        Action = [
          "codedeploy:PutLifecycleEventHookExecutionStatus",
          "codedeploy:GetDeployment"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = "secretsmanager:GetSecretValue"
        Resource = [
          "arn:aws:secretsmanager:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:secret:nt548/app-secrets-*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "codedeploy_hook_lambda_attach" {
  role       = aws_iam_role.codedeploy_hook_lambda.name
  policy_arn = aws_iam_policy.codedeploy_hook_lambda_policy.arn
}
