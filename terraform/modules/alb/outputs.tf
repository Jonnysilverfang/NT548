output "alb_arn" {
  description = "ARN of the shared ALB"
  value       = aws_lb.main.arn
}

output "alb_arn_suffix" {
  description = "ARN suffix of the shared ALB for CloudWatch dimensions"
  value       = aws_lb.main.arn_suffix
}

output "alb_dns_name" {
  description = "DNS name of the shared ALB"
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "Canonical hosted zone ID of the ALB"
  value       = aws_lb.main.zone_id
}

output "http_listener_arn" {
  description = "ARN of the HTTP 80 listener"
  value       = aws_lb_listener.http.arn
}

output "alb_listener_arn" {
  description = "ARN of the primary ALB listener (HTTPS 443 if enabled, else HTTP 80)"
  value       = local.has_cert ? aws_lb_listener.https[0].arn : aws_lb_listener.http.arn
}

output "prod_listener_arn" {
  description = "ARN of the active PROD listener for CodeDeploy"
  value       = local.has_cert ? aws_lb_listener.https[0].arn : aws_lb_listener.http.arn
}

output "test_listener_arn" {
  description = "ARN of the HTTP 8080 Test listener for CodeDeploy"
  value       = aws_lb_listener.test_http.arn
}

output "https_listener_arn" {
  description = "ARN of the HTTPS 443 listener if enabled"
  value       = local.has_cert ? aws_lb_listener.https[0].arn : null
}

output "prod_target_groups" {
  description = "Map of PROD Blue target group ARNs"
  value = {
    frontend = aws_lb_target_group.prod_fe.arn
    user     = aws_lb_target_group.prod_user.arn
    product  = aws_lb_target_group.prod_product.arn
    order    = aws_lb_target_group.prod_order.arn
  }
}

output "prod_target_group_names" {
  description = "Map of PROD Blue target group names"
  value = {
    frontend = aws_lb_target_group.prod_fe.name
    user     = aws_lb_target_group.prod_user.name
    product  = aws_lb_target_group.prod_product.name
    order    = aws_lb_target_group.prod_order.name
  }
}

output "prod_green_target_groups" {
  description = "Map of PROD Green target group ARNs"
  value = {
    frontend = aws_lb_target_group.prod_fe_green.arn
    user     = aws_lb_target_group.prod_user_green.arn
    product  = aws_lb_target_group.prod_product_green.arn
    order    = aws_lb_target_group.prod_order_green.arn
  }
}

output "prod_green_target_group_names" {
  description = "Map of PROD Green target group names"
  value = {
    frontend = aws_lb_target_group.prod_fe_green.name
    user     = aws_lb_target_group.prod_user_green.name
    product  = aws_lb_target_group.prod_product_green.name
    order    = aws_lb_target_group.prod_order_green.name
  }
}

output "prod_target_group_arn_suffixes" {
  description = "Map of PROD Blue target group ARN suffixes for CloudWatch"
  value = {
    frontend = aws_lb_target_group.prod_fe.arn_suffix
    user     = aws_lb_target_group.prod_user.arn_suffix
    product  = aws_lb_target_group.prod_product.arn_suffix
    order    = aws_lb_target_group.prod_order.arn_suffix
  }
}

output "prod_green_target_group_arn_suffixes" {
  description = "Map of PROD Green target group ARN suffixes for CloudWatch"
  value = {
    frontend = aws_lb_target_group.prod_fe_green.arn_suffix
    user     = aws_lb_target_group.prod_user_green.arn_suffix
    product  = aws_lb_target_group.prod_product_green.arn_suffix
    order    = aws_lb_target_group.prod_order_green.arn_suffix
  }
}
