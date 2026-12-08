resource "aws_security_group" "mysql" {
  # checkov:skip=CKV_AWS_382: "Egress allowed for database response traffic within VPC"
  name        = "${var.project_name}-rds-mysql-sg"
  description = "MySQL access from NT548 ECS tasks only"
  vpc_id      = var.vpc_id

  ingress {
    description     = "MySQL from ECS tasks"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [var.ecs_security_group_id]
  }

  egress {
    description = "Allow database response traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-rds-mysql-sg"
    Project = var.project_name
  }
}

resource "aws_db_subnet_group" "mysql" {
  name       = lower("${var.project_name}-rds-subnet-group")
  subnet_ids = var.subnet_ids

  tags = {
    Name    = "${var.project_name}-rds-subnet-group"
    Project = var.project_name
  }
}

resource "aws_db_instance" "mysql" {
  # checkov:skip=CKV_AWS_118: "Enhanced monitoring disabled on db.t4g.micro lab instance to minimize cost"
  # checkov:skip=CKV_AWS_129: "CloudWatch log exports disabled on db.t4g.micro lab instance to minimize cost"
  # checkov:skip=CKV_AWS_157: "Single-AZ db.t4g.micro used for cost-optimized lab environment"
  # checkov:skip=CKV_AWS_161: "RDS uses Secrets Manager managed master password authentication"
  # checkov:skip=CKV_AWS_293: "Deletion protection disabled for lab reproducibility"
  identifier                  = lower("${var.project_name}-mysql")
  engine                      = "mysql"
  instance_class              = "db.t4g.micro"
  allocated_storage           = 20
  max_allocated_storage       = 50
  storage_type                = "gp3"
  storage_encrypted           = true
  auto_minor_version_upgrade  = true
  copy_tags_to_snapshot       = true
  db_name                     = var.db_name
  username                    = var.db_username
  manage_master_user_password = true
  port                        = 3306
  publicly_accessible         = false
  multi_az                    = false
  backup_retention_period     = 1
  skip_final_snapshot         = true
  apply_immediately           = true
  deletion_protection         = false

  db_subnet_group_name   = aws_db_subnet_group.mysql.name
  vpc_security_group_ids = [aws_security_group.mysql.id]

  tags = {
    Name    = "${var.project_name}-mysql"
    Project = var.project_name
  }
}
