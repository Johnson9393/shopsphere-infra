resource "aws_kms_key" "db" {
  description             = "${local.name} Aurora storage and master secret"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  tags                    = local.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountRoot"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowRds"
        Effect    = "Allow"
        Principal = { Service = "rds.amazonaws.com" }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey",
          "kms:CreateGrant",
          "kms:ListGrants"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "rds.${var.aws_region}.amazonaws.com"
          }
        }
      },
      {
        Sid       = "AllowSecretsManager"
        Effect    = "Allow"
        Principal = { Service = "secretsmanager.amazonaws.com" }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey",
          "kms:CreateGrant"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${var.aws_region}.amazonaws.com"
          }
        }
      }
    ]
  })
}

resource "aws_kms_alias" "db" {
  name          = "alias/${local.name}-aurora"
  target_key_id = aws_kms_key.db.key_id
}


module "db" {
  source = "git::https://github.com/Johnson9393/aws-aurora-module.git?ref=v1.1.0"

  env = var.environment

  vpc_id         = data.terraform_remote_state.network.outputs.vpc_id
  rds_subnet_ids = data.terraform_remote_state.network.outputs.rds_subnet_ids

  allowed_security_group_ids = [
    data.terraform_remote_state.eks.outputs.cluster_security_group_id
  ]

  engine_version                = var.engine_version
  instances                     = var.instances
  backup_retention_period       = var.backup_retention_period
  skip_final_snapshot           = var.skip_final_snapshot
  deletion_protection           = var.deletion_protection
  apply_immediately             = var.apply_immediately
  kms_key_arn                   = aws_kms_key.db.arn
  master_user_secret_kms_key_id = aws_kms_key.db.arn
  default_tags                  = local.tags
}
