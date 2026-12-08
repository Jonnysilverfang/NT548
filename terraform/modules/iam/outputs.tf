output "ecs_task_execution_role_arn" {
  value = aws_iam_role.ecs_task_execution.arn
}

output "ecs_task_role_arn" {
  value = aws_iam_role.ecs_task.arn
}

output "github_oidc_provider_arn" {
  value = local.github_oidc_provider_arn
}

output "gha_dev_role_arn" {
  value = aws_iam_role.gha_dev.arn
}

output "gha_prod_app_role_arn" {
  value = aws_iam_role.gha_prod_app.arn
}

output "gha_prod_infra_role_arn" {
  value = aws_iam_role.gha_prod_infra.arn
}

output "codedeploy_service_role_arn" {
  value = aws_iam_role.codedeploy_service.arn
}

output "codedeploy_hook_lambda_role_arn" {
  value = aws_iam_role.codedeploy_hook_lambda.arn
}
