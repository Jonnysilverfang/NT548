resource "aws_sns_topic" "prod_approval" {
  # checkov:skip=CKV_AWS_26: "Approval topics use alias/aws/sns; CloudWatch Alarm topic omits KMS because CloudWatch Alarms cannot access AWS-managed alias/aws/sns without a paid CMK"
  name              = var.topic_name
  kms_master_key_id = var.kms_master_key_id

  tags = {
    Name        = var.topic_name
    Environment = "prod"
    Project     = "NT548"
  }
}

resource "aws_sns_topic_subscription" "email_sub" {
  count     = var.approval_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.prod_approval.arn
  protocol  = "email"
  endpoint  = var.approval_email
}
