data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  backend_log_groups = {
    for k, v in var.log_group_names : k => v
    if contains(["user", "product", "order"], k)
  }
  use_lambda_backend = var.archive_backend == "lambda"
}

# 1. S3 Log Archive Bucket (AES256, Block Public Access, Versioning, Enforce TLS, Lifecycle 30d Glacier IR / 90d Expire)
resource "aws_s3_bucket" "log_archive" {
  # checkov:skip=CKV_AWS_18: "Access logging omitted on log archive bucket to prevent recursive logging and lab cost"
  # checkov:skip=CKV_AWS_144: "Cross-region replication omitted for single-region lab observability stack"
  # checkov:skip=CKV_AWS_145: "AES256 SSE-S3 encryption used to avoid KMS key cost in lab account"
  # checkov:skip=CKV2_AWS_62: "S3 event notifications not required for Athena-partitioned archive bucket"
  bucket        = "${var.project_name}-logs-archive-${data.aws_caller_identity.current.account_id}"
  force_destroy = true

  tags = {
    Name        = "${var.project_name}-logs-archive-${data.aws_caller_identity.current.account_id}"
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_s3_bucket_versioning" "log_archive" {
  bucket = aws_s3_bucket.log_archive.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "log_archive" {
  bucket = aws_s3_bucket.log_archive.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "log_archive" {
  bucket                  = aws_s3_bucket.log_archive.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "log_archive_tls" {
  bucket = aws_s3_bucket.log_archive.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_s3_bucket.log_archive.arn,
        "${aws_s3_bucket.log_archive.arn}/*"
      ]
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }]
  })
}

resource "aws_s3_bucket_lifecycle_configuration" "log_archive" {
  bucket = aws_s3_bucket.log_archive.id

  rule {
    id     = "archive-and-expire-logs"
    status = "Enabled"

    filter {
      prefix = "logs/"
    }

    transition {
      days          = 30
      storage_class = "GLACIER_IR"
    }

    expiration {
      days = 90
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# 2. CloudWatch Metric Filters with Dimensions (Namespace: NT548/LogMetrics)
resource "aws_cloudwatch_log_metric_filter" "app_error_count" {
  for_each = local.backend_log_groups

  name           = "${var.project_name}-${var.environment}-${each.key}-app-error-count"
  log_group_name = each.value
  pattern        = "{ $.status_code >= 500 || $.level = \"ERROR\" }"

  metric_transformation {
    name      = "AppErrorCount"
    namespace = var.metric_namespace
    value     = "1"
    unit      = "Count"
    dimensions = {
      Service     = "$.service"
      Environment = "$.environment"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "auth_login_failed_count" {
  count = contains(keys(var.log_group_names), "user") ? 1 : 0

  name           = "${var.project_name}-${var.environment}-auth-login-failed-count"
  log_group_name = var.log_group_names["user"]
  pattern        = "{ $.route = \"/api/users/login\" && $.status_code = 401 }"

  metric_transformation {
    name      = "AuthLoginFailedCount"
    namespace = var.metric_namespace
    value     = "1"
    unit      = "Count"
    dimensions = {
      Service     = "$.service"
      Environment = "$.environment"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "api_latency_ms" {
  for_each = local.backend_log_groups

  name           = "${var.project_name}-${var.environment}-${each.key}-api-latency-ms"
  log_group_name = each.value
  pattern        = "{ $.duration_ms = * }"

  metric_transformation {
    name      = "ApiLatencyMs"
    namespace = var.metric_namespace
    value     = "$.duration_ms"
    unit      = "Milliseconds"
    dimensions = {
      Service     = "$.service"
      Environment = "$.environment"
    }
  }
}

# 3. Lambda Log Archiver (CloudWatch Subscription Filters -> Lambda -> S3 .jsonl.gz)
data "archive_file" "log_archiver" {
  count       = local.use_lambda_backend ? 1 : 0
  type        = "zip"
  source_file = "${path.module}/../../../lambda/log_archiver/index.py"
  output_path = "${path.module}/log_archiver.zip"
}

resource "aws_cloudwatch_log_group" "log_archiver" {
  # checkov:skip=CKV_AWS_158: "Default CloudWatch encryption is sufficient for lab log archiver function"
  # checkov:skip=CKV_AWS_338: "7-day retention for lab log archiver diagnostics"
  count             = local.use_lambda_backend ? 1 : 0
  name              = "/aws/lambda/${var.project_name}-log-archiver"
  retention_in_days = 7
}

resource "aws_iam_role" "log_archiver" {
  count = local.use_lambda_backend ? 1 : 0
  name  = "${var.project_name}-log-archiver-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })

  tags = {
    Name        = "${var.project_name}-log-archiver-role"
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_iam_role_policy" "log_archiver" {
  count = local.use_lambda_backend ? 1 : 0
  name  = "${var.project_name}-log-archiver-policy"
  role  = aws_iam_role.log_archiver[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteArchivedLogsToS3"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.log_archive.arn}/logs/*"
      },
      {
        Sid    = "WriteOwnLambdaLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.log_archiver[0].arn}:*"
      },
      {
        Sid    = "EnableXRayTracing"
        Effect = "Allow"
        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_lambda_function" "log_archiver" {
  # checkov:skip=CKV_AWS_115: "Concurrency limit skipped for low-volume lab log archiver"
  # checkov:skip=CKV_AWS_116: "Async CloudWatch Logs subscription retries handled natively"
  # checkov:skip=CKV_AWS_117: "Log archiver only writes to S3 over AWS public endpoint, no VPC attachment needed"
  # checkov:skip=CKV_AWS_173: "Environment variables hold only non-secret bucket and environment names"
  # checkov:skip=CKV_AWS_272: "Code signing not required for internal lab repository"
  count            = local.use_lambda_backend ? 1 : 0
  function_name    = "${var.project_name}-log-archiver"
  role             = aws_iam_role.log_archiver[0].arn
  handler          = "index.lambda_handler"
  runtime          = "python3.12"
  timeout          = 30
  memory_size      = 128
  filename         = data.archive_file.log_archiver[0].output_path
  source_code_hash = data.archive_file.log_archiver[0].output_base64sha256

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      ARCHIVE_BUCKET = aws_s3_bucket.log_archive.id
      ENVIRONMENT    = var.environment
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.log_archiver,
    aws_iam_role_policy.log_archiver
  ]

  tags = {
    Name        = "${var.project_name}-log-archiver"
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_lambda_permission" "allow_cloudwatch_logs" {
  for_each = local.use_lambda_backend ? var.log_group_names : {}

  statement_id   = "AllowExecutionFromCWLogs-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.log_archiver[0].function_name
  principal      = "logs.${data.aws_region.current.name}.amazonaws.com"
  source_account = data.aws_caller_identity.current.account_id
  source_arn     = "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:${each.value}:*"
}

resource "aws_cloudwatch_log_subscription_filter" "archive_to_lambda" {
  for_each = local.use_lambda_backend ? var.log_group_names : {}

  name            = "${var.project_name}-${var.environment}-${each.key}-to-s3-archive"
  log_group_name  = each.value
  filter_pattern  = ""
  destination_arn = aws_lambda_function.log_archiver[0].arn

  depends_on = [aws_lambda_permission.allow_cloudwatch_logs]
}
