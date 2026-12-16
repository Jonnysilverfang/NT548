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

# Application credentials are managed outside Terraform so their values never
# enter plans, state files, build logs, or task-definition environment blocks.
data "aws_secretsmanager_secret" "app" {
  name = "nt548/app-secrets"
}

# 1. SNS Topics for Manual Approvals (published by GitHub Actions workflows)
module "sns_infra" {
  source         = "../../modules/sns"
  approval_email = var.approval_email
  topic_name     = "nt548-prod-infra-approval"
}

module "sns_app" {
  source         = "../../modules/sns"
  approval_email = var.approval_email
  topic_name     = "nt548-prod-deployment-approval"
}

module "sns_alerts" {
  source            = "../../modules/sns"
  approval_email    = var.alert_email
  topic_name        = "nt548-system-alerts"
  kms_master_key_id = null
}

# 2. ECS Cluster & PROD Services (24/7 Fleet with Rolling Deployment)
module "ecs" {
  source                    = "../../modules/ecs"
  cluster_name              = "nt548-cluster"
  vpc_id                    = data.terraform_remote_state.shared.outputs.vpc_id
  subnet_ids                = data.terraform_remote_state.shared.outputs.public_subnet_ids
  security_group_id         = data.terraform_remote_state.shared.outputs.ecs_tasks_security_group_id
  execution_role_arn        = data.terraform_remote_state.shared.outputs.ecs_task_execution_role_arn
  task_role_arn             = data.terraform_remote_state.shared.outputs.ecs_task_role_arn
  prod_target_groups        = data.terraform_remote_state.shared.outputs.prod_target_groups
  frontend_api_host         = data.terraform_remote_state.shared.outputs.enable_custom_domain ? data.terraform_remote_state.shared.outputs.domain_name : data.terraform_remote_state.shared.outputs.alb_dns_name
  frontend_api_scheme       = data.terraform_remote_state.shared.outputs.enable_custom_domain ? "https" : "http"
  app_secret_arn            = data.aws_secretsmanager_secret.app.arn
  db_host                   = data.terraform_remote_state.shared.outputs.rds_endpoint
  db_name                   = data.terraform_remote_state.shared.outputs.rds_database_name
  db_credentials_secret_arn = data.terraform_remote_state.shared.outputs.rds_credentials_secret_arn
  service_desired_count     = var.service_desired_count
  observability_image       = var.observability_image

  image_urls = {
    frontend = "${data.terraform_remote_state.shared.outputs.prod_repository_urls["nt548-prod-frontend"]}:${coalesce(var.frontend_image_tag, var.app_image_tag)}"
    user     = "${data.terraform_remote_state.shared.outputs.prod_repository_urls["nt548-prod-user"]}:${coalesce(var.user_image_tag, var.app_image_tag)}"
    product  = "${data.terraform_remote_state.shared.outputs.prod_repository_urls["nt548-prod-product"]}:${coalesce(var.product_image_tag, var.app_image_tag)}"
    order    = "${data.terraform_remote_state.shared.outputs.prod_repository_urls["nt548-prod-order"]}:${coalesce(var.order_image_tag, var.app_image_tag)}"
  }
}

# 3. CodeDeploy Blue/Green + Lambda API Validator Hook + CloudWatch 5XX Rollback Alarms
module "codedeploy" {
  source                          = "../../modules/codedeploy"
  cluster_name                    = module.ecs.cluster_name
  codedeploy_service_role_arn     = data.terraform_remote_state.shared.outputs.codedeploy_service_role_arn
  lambda_hook_role_arn            = data.terraform_remote_state.shared.outputs.codedeploy_hook_lambda_role_arn
  prod_listener_arn               = data.terraform_remote_state.shared.outputs.prod_listener_arn
  test_listener_arn               = data.terraform_remote_state.shared.outputs.test_listener_arn
  alb_dns_name                    = data.terraform_remote_state.shared.outputs.alb_dns_name
  alb_arn_suffix                  = data.terraform_remote_state.shared.outputs.alb_arn_suffix
  app_secret_arn                  = data.aws_secretsmanager_secret.app.arn
  blue_target_group_names         = data.terraform_remote_state.shared.outputs.prod_target_group_names
  green_target_group_names        = data.terraform_remote_state.shared.outputs.prod_green_target_group_names
  blue_target_group_arn_suffixes  = data.terraform_remote_state.shared.outputs.prod_target_group_arn_suffixes
  green_target_group_arn_suffixes = data.terraform_remote_state.shared.outputs.prod_green_target_group_arn_suffixes
  ecs_service_names = {
    frontend = module.ecs.frontend_service_name
    user     = module.ecs.user_service_name
    product  = module.ecs.product_service_name
    order    = module.ecs.order_service_name
  }
  alarm_actions = [module.sns_alerts.topic_arn]
}

# 4. Log Archiving Pipeline (CloudWatch Subscription Filters -> Lambda -> S3) & Metric Filters
module "log_pipeline" {
  source          = "../../modules/log-pipeline"
  project_name    = "nt548"
  environment     = "prod"
  archive_backend = var.archive_backend
  log_group_names = module.ecs.prod_log_group_names
}

# 5. Centralized Monitoring (25 CloudWatch Alarms via SNS + 6-Tier Observability Dashboard)
module "monitoring" {
  source                          = "../../modules/monitoring"
  project_name                    = "nt548"
  environment                     = "prod"
  sns_topic_arn                   = module.sns_alerts.topic_arn
  metric_namespace                = module.log_pipeline.metric_namespace
  alb_arn_suffix                  = data.terraform_remote_state.shared.outputs.alb_arn_suffix
  blue_target_group_arn_suffixes  = data.terraform_remote_state.shared.outputs.prod_target_group_arn_suffixes
  green_target_group_arn_suffixes = data.terraform_remote_state.shared.outputs.prod_green_target_group_arn_suffixes
  cluster_name                    = module.ecs.cluster_name
  ecs_service_names               = module.ecs.prod_services
  rds_instance_id                 = data.terraform_remote_state.shared.outputs.rds_instance_id
  log_archiver_lambda_name        = coalesce(module.log_pipeline.log_archiver_lambda_name, "nt548-log-archiver")
  backend_log_group_names = [
    module.ecs.prod_log_group_names["user"],
    module.ecs.prod_log_group_names["product"],
    module.ecs.prod_log_group_names["order"],
  ]
  extra_alarm_arns = values(module.codedeploy.alarm_arns)
}
