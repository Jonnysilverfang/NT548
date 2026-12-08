locals {
  has_cert = var.enable_https
}

resource "aws_lb" "main" {
  # checkov:skip=CKV_AWS_91: "Access logging not enabled for lab demo ALB to optimize cost and resource usage"
  # checkov:skip=CKV_AWS_150: "Deletion protection disabled for automation and reproducibility"
  # checkov:skip=CKV2_AWS_28: "Ensure public facing ALB are protected by WAF"
  # checkov:skip=CKV2_AWS_20: "HTTP redirects to HTTPS when certificate_arn is provided"
  name                       = "nt548-shared-alb"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [var.security_group_id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true

  enable_deletion_protection = false

  tags = {
    Name        = "nt548-shared-alb"
    Project     = var.project_name
    Environment = "shared"
  }
}

# PROD Blue Target Groups
resource "aws_lb_target_group" "prod_fe" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-fe"
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-fe"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_user" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-user"
  port                 = 5001
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-user"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_product" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-product"
  port                 = 5002
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-product"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_order" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-order"
  port                 = 5003
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-order"
    Environment = "prod"
  }
}

# PROD Green Target Groups (for CodeDeploy Blue/Green)
resource "aws_lb_target_group" "prod_fe_green" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-fe-grn"
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-fe-grn"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_user_green" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-user-grn"
  port                 = 5001
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-user-grn"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_product_green" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-prod-grn"
  port                 = 5002
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-prod-grn"
    Environment = "prod"
  }
}

resource "aws_lb_target_group" "prod_order_green" {
  # checkov:skip=CKV_AWS_378: "Target group communicates over HTTP internally within VPC"
  name                 = "nt548-prod-tg-ord-grn"
  port                 = 5003
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip"
  deregistration_delay = 30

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
    Name        = "nt548-prod-tg-ord-grn"
    Environment = "prod"
  }
}

# HTTP 80 Listener (Forwards when no cert, redirects to HTTPS when cert is enabled)
resource "aws_lb_listener" "http" {
  # checkov:skip=CKV_AWS_2: "HTTP listener port 80 redirects to HTTPS when certificate_arn is provided"
  # checkov:skip=CKV_AWS_103: "HTTP listener redirects to HTTPS when certificate_arn is provided"
  # checkov:skip=CKV2_AWS_20: "HTTP listener redirects to HTTPS when certificate_arn is provided"
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = local.has_cert ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = local.has_cert ? [] : [1]
    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.prod_fe.arn
    }
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}

# HTTPS 443 Listener (Primary PROD listener when custom domain is enabled)
resource "aws_lb_listener" "https" {
  count             = local.has_cert ? 1 : 0
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_fe.arn
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}

# HTTP 8080 Test Listener (For CodeDeploy Blue/Green AfterAllowTestTraffic)
resource "aws_lb_listener" "test_http" {
  # checkov:skip=CKV_AWS_2: "Internal/test listener port 8080 used exclusively by CodeDeploy Blue/Green validation"
  # checkov:skip=CKV_AWS_103: "Test listener port 8080 used exclusively by CodeDeploy Blue/Green validation"
  # checkov:skip=CKV2_AWS_20: "Test listener port 8080 used exclusively by CodeDeploy Blue/Green validation"
  load_balancer_arn = aws_lb.main.arn
  port              = 8080
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_fe_green.arn
  }

  lifecycle {
    ignore_changes = [default_action]
  }
}

# PROD Path-Based Listener Rules on HTTP 80 (when no cert)
resource "aws_lb_listener_rule" "prod_user_http" {
  count        = local.has_cert ? 0 : 1
  listener_arn = aws_lb_listener.http.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_user.arn
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "prod_product_http" {
  count        = local.has_cert ? 0 : 1
  listener_arn = aws_lb_listener.http.arn
  priority     = 101

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_product.arn
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "prod_order_http" {
  count        = local.has_cert ? 0 : 1
  listener_arn = aws_lb_listener.http.arn
  priority     = 102

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_order.arn
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

# PROD Path-Based Listener Rules on HTTPS 443 (when cert enabled)
resource "aws_lb_listener_rule" "prod_user_https" {
  count        = local.has_cert ? 1 : 0
  listener_arn = aws_lb_listener.https[0].arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_user.arn
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "prod_product_https" {
  count        = local.has_cert ? 1 : 0
  listener_arn = aws_lb_listener.https[0].arn
  priority     = 101

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_product.arn
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "prod_order_https" {
  count        = local.has_cert ? 1 : 0
  listener_arn = aws_lb_listener.https[0].arn
  priority     = 102

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_order.arn
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

# CodeDeploy Green Test Path Rules on HTTP 8080
resource "aws_lb_listener_rule" "test_user" {
  listener_arn = aws_lb_listener.test_http.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_user_green.arn
  }

  condition {
    path_pattern {
      values = ["/api/users*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "test_product" {
  listener_arn = aws_lb_listener.test_http.arn
  priority     = 101

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_product_green.arn
  }

  condition {
    path_pattern {
      values = ["/api/products*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}

resource "aws_lb_listener_rule" "test_order" {
  listener_arn = aws_lb_listener.test_http.arn
  priority     = 102

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.prod_order_green.arn
  }

  condition {
    path_pattern {
      values = ["/api/orders*"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }
}
