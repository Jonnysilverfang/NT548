data "aws_region" "current" {}

locals {
  backend_services = {
    user    = "user-service"
    product = "product-service"
    order   = "order-service"
  }

  all_alarm_arns = concat(
    [for a in aws_cloudwatch_metric_alarm.app_error_count : a.arn],
    [aws_cloudwatch_metric_alarm.auth_bruteforce.arn],
    [for a in aws_cloudwatch_metric_alarm.api_latency : a.arn],
    [
      aws_cloudwatch_metric_alarm.alb_elb_5xx.arn,
      aws_cloudwatch_metric_alarm.alb_response_time.arn,
      aws_cloudwatch_metric_alarm.alb_unhealthy_hosts.arn,
    ],
    [for a in aws_cloudwatch_metric_alarm.ecs_cpu : a.arn],
    [for a in aws_cloudwatch_metric_alarm.ecs_memory : a.arn],
    [
      aws_cloudwatch_metric_alarm.rds_cpu.arn,
      aws_cloudwatch_metric_alarm.rds_free_storage.arn,
      aws_cloudwatch_metric_alarm.rds_connections.arn,
    ],
    var.extra_alarm_arns
  )

  effective_sns_topic_arn = var.sns_topic_arn
  logs_insights_sources   = join(" | ", [for lg in var.backend_log_group_names : "SOURCE '${lg}'"])
}

# 2. App LogMetrics Alarms (7 Alarms)
resource "aws_cloudwatch_metric_alarm" "app_error_count" {
  for_each = local.backend_services

  alarm_name          = "${var.project_name}-${var.environment}-${each.key}-app-errors"
  alarm_description   = "Triggers when ${each.value} logs >= 3 ERROR/5XX events in 1 minute"
  namespace           = var.metric_namespace
  metric_name         = "AppErrorCount"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 3
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    Service     = each.value
    Environment = var.environment
  }

  tags = {
    Environment = var.environment
    Service     = each.key
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "auth_bruteforce" {
  alarm_name          = "${var.project_name}-${var.environment}-auth-bruteforce"
  alarm_description   = "Triggers when user-service sees >= 5 failed logins (HTTP 401) in 5 minutes"
  namespace           = var.metric_namespace
  metric_name         = "AuthLoginFailedCount"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    Service     = "user-service"
    Environment = var.environment
  }

  tags = {
    Environment = var.environment
    Service     = "user"
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "api_latency" {
  for_each = local.backend_services

  alarm_name          = "${var.project_name}-${var.environment}-${each.key}-api-latency"
  alarm_description   = "Triggers when ${each.value} average API latency >= 1000ms for 2 consecutive minutes"
  namespace           = var.metric_namespace
  metric_name         = "ApiLatencyMs"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1000
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    Service     = each.value
    Environment = var.environment
  }

  tags = {
    Environment = var.environment
    Service     = each.key
    Project     = upper(var.project_name)
  }
}

# 3. ALB Alarms (3 Alarms)
resource "aws_cloudwatch_metric_alarm" "alb_elb_5xx" {
  alarm_name          = "${var.project_name}-${var.environment}-alb-elb-5xx"
  alarm_description   = "Triggers when ALB generates >= 5 ELB 5XX errors in 1 minute"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    LoadBalancer = var.alb_arn_suffix
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_response_time" {
  alarm_name          = "${var.project_name}-${var.environment}-alb-response-time"
  alarm_description   = "Triggers when ALB average TargetResponseTime >= 1.5s for 2 consecutive minutes"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1.5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    LoadBalancer = var.alb_arn_suffix
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts" {
  alarm_name          = "${var.project_name}-${var.environment}-alb-unhealthy-hosts"
  alarm_description   = "Triggers when any PROD Blue/Green target group has >= 1 unhealthy host for 2 consecutive minutes"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  metric_query {
    id          = "max_unhealthy"
    expression  = "MAX(METRICS())"
    label       = "Max UnHealthy Hosts"
    return_data = true
  }

  dynamic "metric_query" {
    for_each = var.blue_target_group_arn_suffixes
    content {
      id = "blue_${metric_query.key}"
      metric {
        metric_name = "UnHealthyHostCount"
        namespace   = "AWS/ApplicationELB"
        period      = 60
        stat        = "Maximum"
        dimensions = {
          LoadBalancer = var.alb_arn_suffix
          TargetGroup  = metric_query.value
        }
      }
    }
  }

  dynamic "metric_query" {
    for_each = var.green_target_group_arn_suffixes
    content {
      id = "green_${metric_query.key}"
      metric {
        metric_name = "UnHealthyHostCount"
        namespace   = "AWS/ApplicationELB"
        period      = 60
        stat        = "Maximum"
        dimensions = {
          LoadBalancer = var.alb_arn_suffix
          TargetGroup  = metric_query.value
        }
      }
    }
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

# 4. ECS Fargate Alarms (8 Alarms: CPU + Memory for all 4 PROD services)
resource "aws_cloudwatch_metric_alarm" "ecs_cpu" {
  for_each = var.ecs_service_names

  alarm_name          = "${var.project_name}-${var.environment}-${each.key}-ecs-cpu"
  alarm_description   = "Triggers when ECS service ${each.value} CPUUtilization >= 80% for 2 consecutive minutes"
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    ClusterName = var.cluster_name
    ServiceName = each.value
  }

  tags = {
    Environment = var.environment
    Service     = each.key
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "ecs_memory" {
  for_each = var.ecs_service_names

  alarm_name          = "${var.project_name}-${var.environment}-${each.key}-ecs-memory"
  alarm_description   = "Triggers when ECS service ${each.value} MemoryUtilization >= 80% for 2 consecutive minutes"
  namespace           = "AWS/ECS"
  metric_name         = "MemoryUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    ClusterName = var.cluster_name
    ServiceName = each.value
  }

  tags = {
    Environment = var.environment
    Service     = each.key
    Project     = upper(var.project_name)
  }
}

# 5. RDS MySQL Alarms (3 Alarms)
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${var.project_name}-${var.environment}-rds-cpu"
  alarm_description   = "Triggers when RDS ${var.rds_instance_id} CPUUtilization >= 80% for 2 consecutive minutes"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_free_storage" {
  alarm_name          = "${var.project_name}-${var.environment}-rds-free-storage"
  alarm_description   = "Triggers when RDS ${var.rds_instance_id} FreeStorageSpace < 2 GB"
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 2147483648
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

resource "aws_cloudwatch_metric_alarm" "rds_connections" {
  alarm_name          = "${var.project_name}-${var.environment}-rds-connections"
  alarm_description   = "Triggers when RDS ${var.rds_instance_id} DatabaseConnections >= 50 for 2 consecutive minutes"
  namespace           = "AWS/RDS"
  metric_name         = "DatabaseConnections"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 50
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.effective_sns_topic_arn]
  ok_actions          = [local.effective_sns_topic_arn]

  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id
  }

  tags = {
    Environment = var.environment
    Project     = upper(var.project_name)
  }
}

# 6. CloudWatch Observability Dashboard (6-tier, 24-column grid, 13 widgets)
resource "aws_cloudwatch_dashboard" "observability" {
  dashboard_name = "${var.project_name}-observability-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      # Tier 1: Executive Overview
      {
        type   = "alarm"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "System Alarm Status (25 Alarms)"
          alarms = local.all_alarm_arns
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Key KPIs Single Value"
          view   = "singleValue"
          region = data.aws_region.current.name
          period = 300
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix, { stat = "Sum", label = "ALB Requests (5m)" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "p95", label = "ALB Latency p95 (s)" }],
            [var.metric_namespace, "AppErrorCount", "Service", "user-service", "Environment", var.environment, { id = "e_u", stat = "Sum", visible = false }],
            [var.metric_namespace, "AppErrorCount", "Service", "product-service", "Environment", var.environment, { id = "e_p", stat = "Sum", visible = false }],
            [var.metric_namespace, "AppErrorCount", "Service", "order-service", "Environment", var.environment, { id = "e_o", stat = "Sum", visible = false }],
            [{ expression = "FILL(e_u,0)+FILL(e_p,0)+FILL(e_o,0)", label = "App Errors (5m)", id = "e_tot" }],
            [var.metric_namespace, "AuthLoginFailedCount", "Service", "user-service", "Environment", var.environment, { stat = "Sum", label = "Auth 401 Failed (5m)" }]
          ]
        }
      },

      # Tier 2: Application Dimension Metrics
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 8
        height = 6
        properties = {
          title  = "App Errors by Service"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Sum"
          metrics = [
            [var.metric_namespace, "AppErrorCount", "Service", "user-service", "Environment", var.environment, { label = "user-service" }],
            [var.metric_namespace, "AppErrorCount", "Service", "product-service", "Environment", var.environment, { label = "product-service" }],
            [var.metric_namespace, "AppErrorCount", "Service", "order-service", "Environment", var.environment, { label = "order-service" }]
          ]
          annotations = {
            horizontal = [{ label = "Alarm Threshold (3)", value = 3, color = "#d62728" }]
          }
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 6
        width  = 8
        height = 6
        properties = {
          title  = "Auth 401 Brute-force"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 300
          stat   = "Sum"
          metrics = [
            [var.metric_namespace, "AuthLoginFailedCount", "Service", "user-service", "Environment", var.environment, { label = "Failed Logins (401)" }]
          ]
          annotations = {
            horizontal = [{ label = "Brute-force Threshold (5)", value = 5, color = "#d62728" }]
          }
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 6
        width  = 8
        height = 6
        properties = {
          title  = "API Latency by Service (ms)"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Average"
          metrics = [
            [var.metric_namespace, "ApiLatencyMs", "Service", "user-service", "Environment", var.environment, { label = "user-service" }],
            [var.metric_namespace, "ApiLatencyMs", "Service", "product-service", "Environment", var.environment, { label = "product-service" }],
            [var.metric_namespace, "ApiLatencyMs", "Service", "order-service", "Environment", var.environment, { label = "order-service" }]
          ]
          annotations = {
            horizontal = [{ label = "Latency Threshold (1000ms)", value = 1000, color = "#d62728" }]
          }
        }
      },

      # Tier 3: ALB Traffic & Health
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6
        properties = {
          title  = "HTTP Status Codes (2XX/4XX/5XX)"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Sum"
          metrics = [
            ["AWS/ApplicationELB", "HTTPCode_Target_2XX_Count", "LoadBalancer", var.alb_arn_suffix, { label = "Target 2XX" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_4XX_Count", "LoadBalancer", var.alb_arn_suffix, { label = "Target 4XX" }],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", var.alb_arn_suffix, { label = "Target 5XX" }],
            ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", "LoadBalancer", var.alb_arn_suffix, { label = "ELB 5XX" }]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 12
        width  = 12
        height = 6
        properties = {
          title  = "ALB Response Time & UnHealthy Hosts"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "Average", label = "Response Time Avg (s)" }],
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "p95", label = "Response Time p95 (s)" }],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "LoadBalancer", var.alb_arn_suffix, "TargetGroup", var.blue_target_group_arn_suffixes["frontend"], { stat = "Maximum", yAxis = "right", label = "UnHealthy FE (Blue)" }],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "LoadBalancer", var.alb_arn_suffix, "TargetGroup", var.blue_target_group_arn_suffixes["user"], { stat = "Maximum", yAxis = "right", label = "UnHealthy User (Blue)" }],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "LoadBalancer", var.alb_arn_suffix, "TargetGroup", var.blue_target_group_arn_suffixes["product"], { stat = "Maximum", yAxis = "right", label = "UnHealthy Product (Blue)" }],
            ["AWS/ApplicationELB", "UnHealthyHostCount", "LoadBalancer", var.alb_arn_suffix, "TargetGroup", var.blue_target_group_arn_suffixes["order"], { stat = "Maximum", yAxis = "right", label = "UnHealthy Order (Blue)" }]
          ]
          annotations = {
            horizontal = [{ label = "Latency Threshold (1.5s)", value = 1.5, color = "#d62728" }]
          }
        }
      },

      # Tier 4: ECS Fargate Compute
      {
        type   = "metric"
        x      = 0
        y      = 18
        width  = 12
        height = 6
        properties = {
          title  = "ECS CPU Utilization (%)"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Average"
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["frontend"], { label = "frontend" }],
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["user"], { label = "user" }],
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["product"], { label = "product" }],
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["order"], { label = "order" }]
          ]
          annotations = {
            horizontal = [{ label = "CPU Threshold (80%)", value = 80, color = "#d62728" }]
          }
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 18
        width  = 12
        height = 6
        properties = {
          title  = "ECS Memory Utilization (%)"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Average"
          metrics = [
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["frontend"], { label = "frontend" }],
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["user"], { label = "user" }],
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["product"], { label = "product" }],
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", var.ecs_service_names["order"], { label = "order" }]
          ]
          annotations = {
            horizontal = [{ label = "Memory Threshold (80%)", value = 80, color = "#d62728" }]
          }
        }
      },

      # Tier 5: RDS MySQL
      {
        type   = "metric"
        x      = 0
        y      = 24
        width  = 12
        height = 6
        properties = {
          title  = "RDS CPU & Connections"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          stat   = "Average"
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.rds_instance_id, { label = "CPU (%)" }],
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", var.rds_instance_id, { yAxis = "right", label = "DB Connections" }]
          ]
          annotations = {
            horizontal = [
              { label = "CPU Threshold (80%)", value = 80, color = "#d62728" },
              { label = "Connections Threshold (50)", value = 50, yAxis = "right", color = "#ff7f0e" }
            ]
          }
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 24
        width  = 12
        height = 6
        properties = {
          title  = "RDS Free Storage & Memory"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 300
          stat   = "Average"
          metrics = [
            ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", var.rds_instance_id, { label = "Free Storage (Bytes)" }],
            ["AWS/RDS", "FreeableMemory", "DBInstanceIdentifier", var.rds_instance_id, { yAxis = "right", label = "Freeable Memory (Bytes)" }]
          ]
          annotations = {
            horizontal = [{ label = "Free Storage Threshold (2 GB)", value = 2147483648, color = "#d62728" }]
          }
        }
      },

      # Tier 6: Log Pipeline & Live Errors
      {
        type   = "metric"
        x      = 0
        y      = 30
        width  = 8
        height = 6
        properties = {
          title  = "Lambda Log Archiver Health"
          view   = "timeSeries"
          region = data.aws_region.current.name
          period = 60
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", var.log_archiver_lambda_name, { stat = "Sum", label = "Invocations" }],
            ["AWS/Lambda", "Errors", "FunctionName", var.log_archiver_lambda_name, { stat = "Sum", label = "Errors" }],
            ["AWS/Lambda", "Duration", "FunctionName", var.log_archiver_lambda_name, { stat = "Average", yAxis = "right", label = "Duration Avg (ms)" }]
          ]
        }
      },
      {
        type   = "log"
        x      = 8
        y      = 30
        width  = 16
        height = 6
        properties = {
          title  = "Live Error Logs (Logs Insights)"
          region = data.aws_region.current.name
          view   = "table"
          query  = "${local.logs_insights_sources} | fields @timestamp, service, method, route, status_code, duration_ms, trace_id | filter status_code >= 400 or level = \"ERROR\" | sort @timestamp desc | limit 20"
        }
      }
    ]
  })
}
