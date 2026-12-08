data "aws_caller_identity" "current" {}

data "terraform_remote_state" "shared" {
  backend = "s3"
  config = {
    bucket       = "nt548-terraform-state-${data.aws_caller_identity.current.account_id}"
    key          = "shared/terraform.tfstate"
    region       = var.aws_region
    use_lockfile = true
  }
}

data "aws_secretsmanager_secret" "app" {
  name = "nt548/app-secrets"
}

locals {
  dev_images = {
    frontend = "${data.terraform_remote_state.shared.outputs.dev_repository_urls["nt548-dev-frontend"]}:${coalesce(var.frontend_image_tag, var.app_image_tag)}"
    user     = "${data.terraform_remote_state.shared.outputs.dev_repository_urls["nt548-dev-user"]}:${coalesce(var.user_image_tag, var.app_image_tag)}"
    product  = "${data.terraform_remote_state.shared.outputs.dev_repository_urls["nt548-dev-product"]}:${coalesce(var.product_image_tag, var.app_image_tag)}"
    order    = "${data.terraform_remote_state.shared.outputs.dev_repository_urls["nt548-dev-order"]}:${coalesce(var.order_image_tag, var.app_image_tag)}"
  }
}

# 1. Persistent DEV Target Groups on Shared VPC
resource "aws_lb_target_group" "dev_fe" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-dev-tg-fe"
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = data.terraform_remote_state.shared.outputs.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name        = "nt548-dev-tg-fe"
    Environment = "dev"
    Project     = "NT548"
  }
}

resource "aws_lb_target_group" "dev_user" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-dev-tg-user"
  port                 = 5001
  protocol             = "HTTP"
  vpc_id               = data.terraform_remote_state.shared.outputs.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name        = "nt548-dev-tg-user"
    Environment = "dev"
    Project     = "NT548"
  }
}

resource "aws_lb_target_group" "dev_product" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-dev-tg-product"
  port                 = 5002
  protocol             = "HTTP"
  vpc_id               = data.terraform_remote_state.shared.outputs.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name        = "nt548-dev-tg-product"
    Environment = "dev"
    Project     = "NT548"
  }
}

resource "aws_lb_target_group" "dev_order" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-dev-tg-order"
  port                 = 5003
  protocol             = "HTTP"
  vpc_id               = data.terraform_remote_state.shared.outputs.vpc_id
  target_type          = "ip"
  deregistration_delay = 15

  health_check {
    path                = "/health"
    protocol            = "HTTP"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name        = "nt548-dev-tg-order"
    Environment = "dev"
    Project     = "NT548"
  }
}

# 2. Shared ALB Cookie-Based Listener Rules (Priority 10-13 > PROD 100-102)
resource "aws_lb_listener_rule" "dev_user" {
  listener_arn = data.terraform_remote_state.shared.outputs.http_listener_arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_user.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_product" {
  listener_arn = data.terraform_remote_state.shared.outputs.http_listener_arn
  priority     = 11

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_product.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_order" {
  listener_arn = data.terraform_remote_state.shared.outputs.http_listener_arn
  priority     = 12

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_order.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_frontend" {
  listener_arn = data.terraform_remote_state.shared.outputs.http_listener_arn
  priority     = 13

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_fe.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/*"]
    }
  }
}

# Shared ALB HTTPS 443 Cookie + Host Rules (when custom domain HTTPS listener is enabled)
locals {
  has_https = data.terraform_remote_state.shared.outputs.https_listener_arn != null
  dev_host  = "dev.${data.terraform_remote_state.shared.outputs.domain_name}"
}

resource "aws_lb_listener_rule" "dev_user_https" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_user.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_product_https" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 11

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_product.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_order_https" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 12

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_order.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_frontend_https" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 13

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_fe.arn
  }

  condition {
    http_header {
      http_header_name = "Cookie"
      values           = ["*${var.dev_cookie_value}*"]
    }
  }

  condition {
    path_pattern {
      values = ["/*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_host_user" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_user.arn
  }

  condition {
    host_header {
      values = [local.dev_host]
    }
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_host_product" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 21

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_product.arn
  }

  condition {
    host_header {
      values = [local.dev_host]
    }
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_host_order" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 22

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_order.arn
  }

  condition {
    host_header {
      values = [local.dev_host]
    }
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }
}

resource "aws_lb_listener_rule" "dev_host_frontend" {
  count        = local.has_https ? 1 : 0
  listener_arn = data.terraform_remote_state.shared.outputs.https_listener_arn
  priority     = 23

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dev_fe.arn
  }

  condition {
    host_header {
      values = [local.dev_host]
    }
  }

  condition {
    path_pattern {
      values = ["/*"]
    }
  }
}

# 3. Lightweight DEV Task Definitions (256 CPU / 512 MB, no ADOT sidecar)
resource "aws_ecs_task_definition" "dev_frontend" {
  family                   = "nt548-dev-frontend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = data.terraform_remote_state.shared.outputs.ecs_task_execution_role_arn
  task_role_arn            = data.terraform_remote_state.shared.outputs.ecs_task_role_arn

  container_definitions = jsonencode([{
    name      = "frontend"
    image     = local.dev_images.frontend
    essential = true
    portMappings = [{
      containerPort = 80
      protocol      = "tcp"
    }]
    environment = [
      { name = "ENVIRONMENT", value = "dev" },
      { name = "USER_SERVICE_HOST", value = data.terraform_remote_state.shared.outputs.alb_dns_name },
      { name = "USER_SERVICE_PORT", value = "80" },
      { name = "PRODUCT_SERVICE_HOST", value = data.terraform_remote_state.shared.outputs.alb_dns_name },
      { name = "PRODUCT_SERVICE_PORT", value = "80" },
      { name = "ORDER_SERVICE_HOST", value = data.terraform_remote_state.shared.outputs.alb_dns_name },
      { name = "ORDER_SERVICE_PORT", value = "80" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = "/nt548/dev/frontend"
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "dev"
        mode                  = "blocking"
      }
    }
  }])
}

resource "aws_ecs_task_definition" "dev_user" {
  family                   = "nt548-dev-user"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = data.terraform_remote_state.shared.outputs.ecs_task_execution_role_arn
  task_role_arn            = data.terraform_remote_state.shared.outputs.ecs_task_role_arn

  container_definitions = jsonencode([{
    name      = "user"
    image     = local.dev_images.user
    essential = true
    portMappings = [{
      containerPort = 5001
      protocol      = "tcp"
    }]
    environment = [
      { name = "ENVIRONMENT", value = "dev" },
      { name = "PORT", value = "5001" },
      { name = "NODE_ENV", value = "production" },
      { name = "ADMIN_EMAIL", value = "admin@nt548.local" },
      { name = "DB_HOST", value = data.terraform_remote_state.shared.outputs.rds_endpoint },
      { name = "DB_PORT", value = "3306" },
      { name = "DB_NAME", value = var.dev_db_name }
    ]
    secrets = [
      { name = "JWT_SECRET", valueFrom = "${data.aws_secretsmanager_secret.app.arn}:JWT_SECRET::" },
      { name = "ADMIN_PASSWORD", valueFrom = "${data.aws_secretsmanager_secret.app.arn}:ADMIN_PASSWORD::" },
      { name = "DB_USER", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:username::" },
      { name = "DB_PASSWORD", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:password::" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = "/nt548/dev/user"
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "dev"
        mode                  = "blocking"
      }
    }
  }])
}

resource "aws_ecs_task_definition" "dev_product" {
  family                   = "nt548-dev-product"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = data.terraform_remote_state.shared.outputs.ecs_task_execution_role_arn
  task_role_arn            = data.terraform_remote_state.shared.outputs.ecs_task_role_arn

  container_definitions = jsonencode([{
    name      = "product"
    image     = local.dev_images.product
    essential = true
    portMappings = [{
      containerPort = 5002
      protocol      = "tcp"
    }]
    environment = [
      { name = "ENVIRONMENT", value = "dev" },
      { name = "PORT", value = "5002" },
      { name = "DB_HOST", value = data.terraform_remote_state.shared.outputs.rds_endpoint },
      { name = "DB_PORT", value = "3306" },
      { name = "DB_NAME", value = var.dev_db_name }
    ]
    secrets = [
      { name = "JWT_SECRET", valueFrom = "${data.aws_secretsmanager_secret.app.arn}:JWT_SECRET::" },
      { name = "DB_USER", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:username::" },
      { name = "DB_PASSWORD", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:password::" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = "/nt548/dev/product"
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "dev"
        mode                  = "blocking"
      }
    }
  }])
}

resource "aws_ecs_task_definition" "dev_order" {
  family                   = "nt548-dev-order"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = data.terraform_remote_state.shared.outputs.ecs_task_execution_role_arn
  task_role_arn            = data.terraform_remote_state.shared.outputs.ecs_task_role_arn

  container_definitions = jsonencode([{
    name      = "order"
    image     = local.dev_images.order
    essential = true
    portMappings = [{
      containerPort = 5003
      protocol      = "tcp"
    }]
    environment = [
      { name = "ENVIRONMENT", value = "dev" },
      { name = "PORT", value = "5003" },
      { name = "DB_HOST", value = data.terraform_remote_state.shared.outputs.rds_endpoint },
      { name = "DB_PORT", value = "3306" },
      { name = "DB_NAME", value = var.dev_db_name },
      { name = "USER_SERVICE_URL", value = "http://${data.terraform_remote_state.shared.outputs.alb_dns_name}/api/users" },
      { name = "PRODUCT_SERVICE_URL", value = "http://${data.terraform_remote_state.shared.outputs.alb_dns_name}/api/products" }
    ]
    secrets = [
      { name = "JWT_SECRET", valueFrom = "${data.aws_secretsmanager_secret.app.arn}:JWT_SECRET::" },
      { name = "DB_USER", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:username::" },
      { name = "DB_PASSWORD", valueFrom = "${data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn}:password::" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = "/nt548/dev/order"
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "dev"
        mode                  = "blocking"
      }
    }
  }])
}

# 4. Persistent Lightweight DEV ECS Services (FARGATE_SPOT)
resource "aws_ecs_service" "dev_frontend" {
  # checkov:skip=CKV_AWS_333: "Public IP is required in public subnets because this lab intentionally avoids NAT Gateway cost"
  name                               = "nt548-dev-frontend"
  cluster                            = var.cluster_name
  task_definition                    = aws_ecs_task_definition.dev_frontend.arn
  desired_count                      = var.service_desired_count
  platform_version                   = "LATEST"
  health_check_grace_period_seconds  = 60
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = data.terraform_remote_state.shared.outputs.public_subnet_ids
    security_groups  = [data.terraform_remote_state.shared.outputs.ecs_tasks_security_group_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.dev_fe.arn
    container_name   = "frontend"
    container_port   = 80
  }

  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Environment = "dev"
    Service     = "frontend"
    Project     = "NT548"
  }
}

resource "aws_ecs_service" "dev_user" {
  # checkov:skip=CKV_AWS_333: "Public IP is required in public subnets because this lab intentionally avoids NAT Gateway cost"
  name                               = "nt548-dev-user"
  cluster                            = var.cluster_name
  task_definition                    = aws_ecs_task_definition.dev_user.arn
  desired_count                      = var.service_desired_count
  platform_version                   = "LATEST"
  health_check_grace_period_seconds  = 60
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = data.terraform_remote_state.shared.outputs.public_subnet_ids
    security_groups  = [data.terraform_remote_state.shared.outputs.ecs_tasks_security_group_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.dev_user.arn
    container_name   = "user"
    container_port   = 5001
  }

  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Environment = "dev"
    Service     = "user"
    Project     = "NT548"
  }
}

resource "aws_ecs_service" "dev_product" {
  # checkov:skip=CKV_AWS_333: "Public IP is required in public subnets because this lab intentionally avoids NAT Gateway cost"
  name                               = "nt548-dev-product"
  cluster                            = var.cluster_name
  task_definition                    = aws_ecs_task_definition.dev_product.arn
  desired_count                      = var.service_desired_count
  platform_version                   = "LATEST"
  health_check_grace_period_seconds  = 60
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = data.terraform_remote_state.shared.outputs.public_subnet_ids
    security_groups  = [data.terraform_remote_state.shared.outputs.ecs_tasks_security_group_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.dev_product.arn
    container_name   = "product"
    container_port   = 5002
  }

  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Environment = "dev"
    Service     = "product"
    Project     = "NT548"
  }
}

resource "aws_ecs_service" "dev_order" {
  # checkov:skip=CKV_AWS_333: "Public IP is required in public subnets because this lab intentionally avoids NAT Gateway cost"
  name                               = "nt548-dev-order"
  cluster                            = var.cluster_name
  task_definition                    = aws_ecs_task_definition.dev_order.arn
  desired_count                      = var.service_desired_count
  platform_version                   = "LATEST"
  health_check_grace_period_seconds  = 60
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = data.terraform_remote_state.shared.outputs.public_subnet_ids
    security_groups  = [data.terraform_remote_state.shared.outputs.ecs_tasks_security_group_id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.dev_order.arn
    container_name   = "order"
    container_port   = 5003
  }

  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Environment = "dev"
    Service     = "order"
    Project     = "NT548"
  }
}
