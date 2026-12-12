output "codedeploy_app_name" {
  value = aws_codedeploy_app.prod_ecs.name
}

output "deployment_group_names" {
  value = { for k, dg in aws_codedeploy_deployment_group.services : k => dg.deployment_group_name }
}

output "hook_lambda_name" {
  value = aws_lambda_function.api_validator.function_name
}

output "hook_lambda_arn" {
  value = aws_lambda_function.api_validator.arn
}

output "alarm_names" {
  value = { for k, a in aws_cloudwatch_metric_alarm.target_5xx : k => a.alarm_name }
}

output "alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.target_5xx : k => a.arn }
}
