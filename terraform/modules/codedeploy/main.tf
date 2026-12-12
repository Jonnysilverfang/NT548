data "archive_file" "hook" {
  type        = "zip"
  source_file = "${path.module}/../../../lambda/codedeploy_hook/index.py"
  output_path = "${path.module}/codedeploy_hook.zip"
}

resource "aws_cloudwatch_log_group" "hook_logs" {
  # checkov:skip=CKV_AWS_158: "Default CloudWatch encryption is sufficient for lab deployment hook logs"
  # checkov:skip=CKV_AWS_338: "7-day retention for lab deployment hook logs"
  name              = "/aws/lambda/nt548-codedeploy-api-validator"
  retention_in_days = 7
}

resource "aws_lambda_function" "api_validator" {
  # checkov:skip=CKV_AWS_115: "Concurrency limit skipped for low-volume deployment hook on lab account"
  # checkov:skip=CKV_AWS_116: "CodeDeploy hook invokes synchronously with built-in rollback on failure"
  # checkov:skip=CKV_AWS_117: "Hook calls public ALB :8080 test listener, no VPC attachment needed"
  # checkov:skip=CKV_AWS_173: "Environment variables hold only non-secret ALB URL and secret ARN"
  # checkov:skip=CKV_AWS_272: "Code signing not required for internal lab repository"
  function_name    = "nt548-codedeploy-api-validator"
  role             = var.lambda_hook_role_arn
  handler          = "index.lambda_handler"
  runtime          = "python3.12"
  timeout          = 60
  memory_size      = 128
  filename         = data.archive_file.hook.output_path
  source_code_hash = data.archive_file.hook.output_base64sha256

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      TEST_BASE_URL  = "http://${var.alb_dns_name}:8080"
      APP_SECRET_ARN = var.app_secret_arn
      ADMIN_EMAIL    = "admin@nt548.local"
    }
  }

  depends_on = [aws_cloudwatch_log_group.hook_logs]

  tags = {
    Name        = "nt548-codedeploy-api-validator"
    Environment = "prod"
    Project     = "NT548"
  }
}

resource "aws_codedeploy_app" "prod_ecs" {
  compute_platform = "ECS"
  name             = "nt548-prod-ecs"

  tags = {
    Name        = "nt548-prod-ecs"
    Environment = "prod"
    Project     = "NT548"
  }
}

resource "aws_cloudwatch_metric_alarm" "target_5xx" {
  for_each = toset(["frontend", "user", "product", "order"])

  alarm_name          = "nt548-prod-${each.key}-5xx-alarm"
  alarm_description   = "Triggers automatic CodeDeploy Blue/Green rollback when PROD ${each.key} returns HTTP 5XX"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  metric_query {
    id          = "total_5xx"
    expression  = "m_blue + m_green"
    label       = "Total Target 5XX"
    return_data = true
  }

  metric_query {
    id = "m_blue"
    metric {
      metric_name = "HTTPCode_Target_5XX_Count"
      namespace   = "AWS/ApplicationELB"
      period      = 60
      stat        = "Sum"
      dimensions = {
        LoadBalancer = var.alb_arn_suffix
        TargetGroup  = var.blue_target_group_arn_suffixes[each.key]
      }
    }
  }

  metric_query {
    id = "m_green"
    metric {
      metric_name = "HTTPCode_Target_5XX_Count"
      namespace   = "AWS/ApplicationELB"
      period      = 60
      stat        = "Sum"
      dimensions = {
        LoadBalancer = var.alb_arn_suffix
        TargetGroup  = var.green_target_group_arn_suffixes[each.key]
      }
    }
  }

  tags = {
    Environment = "prod"
    Service     = each.key
    Project     = "NT548"
  }
}

resource "aws_codedeploy_deployment_group" "services" {
  for_each = toset(["frontend", "user", "product", "order"])

  app_name               = aws_codedeploy_app.prod_ecs.name
  deployment_config_name = "CodeDeployDefault.ECSAllAtOnce"
  deployment_group_name  = "nt548-prod-${each.key}-dg"
  service_role_arn       = var.codedeploy_service_role_arn

  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE", "DEPLOYMENT_STOP_ON_ALARM"]
  }

  alarm_configuration {
    enabled = true
    alarms  = [aws_cloudwatch_metric_alarm.target_5xx[each.key].alarm_name]
  }

  blue_green_deployment_config {
    deployment_ready_option {
      action_on_timeout = "CONTINUE_DEPLOYMENT"
    }

    terminate_blue_instances_on_deployment_success {
      action                           = "TERMINATE"
      termination_wait_time_in_minutes = 2
    }
  }

  deployment_style {
    deployment_option = "WITH_TRAFFIC_CONTROL"
    deployment_type   = "BLUE_GREEN"
  }

  ecs_service {
    cluster_name = var.cluster_name
    service_name = var.ecs_service_names[each.key]
  }

  load_balancer_info {
    target_group_pair_info {
      prod_traffic_route {
        listener_arns = [var.prod_listener_arn]
      }

      test_traffic_route {
        listener_arns = [var.test_listener_arn]
      }

      target_group {
        name = var.blue_target_group_names[each.key]
      }

      target_group {
        name = var.green_target_group_names[each.key]
      }
    }
  }

  tags = {
    Environment = "prod"
    Service     = each.key
    Project     = "NT548"
  }
}
