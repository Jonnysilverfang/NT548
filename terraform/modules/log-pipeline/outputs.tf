output "log_archive_bucket_name" {
  description = "S3 bucket name storing compressed JSONL log archives"
  value       = aws_s3_bucket.log_archive.id
}

output "log_archive_bucket_arn" {
  description = "S3 bucket ARN storing compressed JSONL log archives"
  value       = aws_s3_bucket.log_archive.arn
}

output "log_archiver_lambda_name" {
  description = "Lambda function name archiving CloudWatch Logs to S3"
  value       = length(aws_lambda_function.log_archiver) > 0 ? aws_lambda_function.log_archiver[0].function_name : null
}

output "log_archiver_lambda_arn" {
  description = "Lambda function ARN archiving CloudWatch Logs to S3"
  value       = length(aws_lambda_function.log_archiver) > 0 ? aws_lambda_function.log_archiver[0].arn : null
}

output "metric_namespace" {
  description = "CloudWatch custom metric namespace created by Metric Filters"
  value       = var.metric_namespace
}
