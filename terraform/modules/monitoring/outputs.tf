output "system_alerts_topic_arn" {
  description = "SNS Topic ARN for centralized system alerts"
  value       = local.effective_sns_topic_arn
}

output "dashboard_name" {
  description = "CloudWatch Observability Dashboard name"
  value       = aws_cloudwatch_dashboard.observability.dashboard_name
}

output "dashboard_url" {
  description = "Direct AWS Console URL for the CloudWatch Observability Dashboard"
  value       = "https://${data.aws_region.current.name}.console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.name}#dashboards:name=${aws_cloudwatch_dashboard.observability.dashboard_name}"
}

output "alarm_arns" {
  description = "List of all CloudWatch Alarm ARNs displayed on the dashboard"
  value       = local.all_alarm_arns
}
