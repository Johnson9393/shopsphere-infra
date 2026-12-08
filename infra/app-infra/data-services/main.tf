resource "aws_security_group" "redis" {
  name        = "${var.environment}-${var.project_name}-redis"
  description = "Redis from this environment private subnets"
  vpc_id      = data.terraform_remote_state.network.outputs.vpc_id

  ingress {
    description = "Redis from the environment private subnets"
    from_port   = 6379
    to_port     = 6379
    protocol    = "tcp"
    cidr_blocks = local.private_cidrs
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_elasticache_subnet_group" "redis" {
  name       = "${var.environment}-${var.project_name}"
  subnet_ids = local.private_subnet_ids
}

locals {
  redis_user_id = "${var.environment}-${var.project_name}-cart"
  # ElastiCache cluster name (replication group): writer, reader, and failover.
  redis_replication_group_id = "${var.environment}-${var.project_name}"
}

# # The account already has a default Redis user. CreateUser would fail, so each
# # environment turns that user off. A connection without the IAM user is rejected.
# resource "terraform_data" "lock_default_redis_user" {
#   triggers_replace = {
#     region = var.aws_region
#     access = "off -@all"
#   }

#   provisioner "local-exec" {
#     command = "aws elasticache modify-user --region ${var.aws_region} --user-id default --access-string 'off -@all' --authentication-mode Type=no-password-required"
#   }
# }

# Commented cuz shouldn't not modify default user. Instead, create a new user and use that for the cart service. The default user is still available for other services that don't need IAM auth.

# Custom default user that is off and client send no username then access string = off will reject and no commands are allowed. We are doing this cux default user has highest priveleges. 
resource "aws_elasticache_user" "default" {
  user_id       = "${var.environment}-${var.project_name}-default"
  user_name     = "default"
  engine        = "redis"
  access_string = "off -@all"
  authentication_mode {
    type = "no-password-required"
  }
}

# Only user that are allowed to access redis is cart user with IAM auth. The default user is off and no access.
resource "aws_elasticache_user" "cart" {
  user_id       = local.redis_user_id
  user_name     = local.redis_user_id
  engine        = "REDIS"
  access_string = "on ~* +@all"

  authentication_mode {
    type = "iam"
  }
}

resource "aws_elasticache_user_group" "cart" {
  engine        = "REDIS"
  # Login list for this cache. The id reuses the cluster name; it is not the cluster.
  user_group_id = local.redis_replication_group_id
  user_ids      = [aws_elasticache_user.default.user_id, aws_elasticache_user.cart.user_id]
}

resource "aws_elasticache_replication_group" "redis" {
  replication_group_id = local.redis_replication_group_id
  description          = "Redis for ${var.environment} ShopSphere"

  engine               = "redis"
  engine_version       = "7.1"
  node_type            = var.redis_node_type
  port                 = 6379
  parameter_group_name = "default.redis7"

  num_cache_clusters         = 2
  automatic_failover_enabled = true
  multi_az_enabled           = true

  subnet_group_name  = aws_elasticache_subnet_group.redis.name
  security_group_ids = [aws_security_group.redis.id]
  user_group_ids     = [aws_elasticache_user_group.cart.user_group_id]

  at_rest_encryption_enabled = true
  kms_key_id                 = aws_kms_key.data.arn
  transit_encryption_enabled = true

  apply_immediately = true
}

resource "aws_kms_key" "data" {
  description             = "Encrypts ${var.environment} ShopSphere Redis, MSK, and data-service secrets"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Allow account administration"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "Allow ElastiCache to encrypt Redis at rest"
        Effect = "Allow"
        Principal = {
          Service = "elasticache.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:CreateGrant",
          "kms:GenerateDataKey",
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "elasticache.${var.aws_region}.amazonaws.com"
          }
        }
      },
      {
        Sid    = "Allow MSK to encrypt brokers at rest"
        Effect = "Allow"
        Principal = {
          Service = "kafka.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:CreateGrant",
          "kms:GenerateDataKey",
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "kafka.${var.aws_region}.amazonaws.com"
          }
        }
      },
      {
        Sid    = "Allow Secrets Manager to encrypt data-service secrets"
        Effect = "Allow"
        Principal = {
          Service = "secretsmanager.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:GenerateDataKey",
          "kms:CreateGrant",
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${var.aws_region}.amazonaws.com"
          }
        }
      },
    ]
  })

  tags = {
    Name = "${var.environment}-${var.project_name}-data"
  }
}

resource "aws_kms_alias" "data" {
  name          = "alias/${var.environment}-${var.project_name}-data"
  target_key_id = aws_kms_key.data.key_id
}

resource "aws_secretsmanager_secret" "redis" {
  name        = "${var.project_name}/${var.environment}/elasticache"
  description = "ElastiCache endpoint for ${var.environment}. Authentication is IAM."
  kms_key_id  = aws_kms_key.data.arn
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "redis" {
  secret_id = aws_secretsmanager_secret.redis.id
  secret_string = jsonencode({
    host                 = aws_elasticache_replication_group.redis.primary_endpoint_address
    port                 = "6379"
    username             = aws_elasticache_user.cart.user_name
    replication_group_id = aws_elasticache_replication_group.redis.id
    auth                 = "iam"
    tls                  = "true"
  })
}

resource "aws_secretsmanager_secret" "cart" {
  name        = "${var.project_name}/${var.environment}/cart-service"
  description = "Cart service Redis endpoint for ${var.environment}. Authentication is IAM."
  kms_key_id  = aws_kms_key.data.arn
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "cart" {
  secret_id = aws_secretsmanager_secret.cart.id
  secret_string = jsonencode({
    host                 = aws_elasticache_replication_group.redis.primary_endpoint_address
    port                 = "6379"
    username             = aws_elasticache_user.cart.user_name
    replication_group_id = aws_elasticache_replication_group.redis.id
    auth                 = "iam"
    tls                  = "true"
  })
}
