resource "aws_kms_key" "eks" {
  count = var.cluster_encryption_enabled ? 1 : 0
  description             = "${local.name} EKS secrets encryption"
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
        Sid       = "EKSClusterRole"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${local.name}-cluster-role" }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey",
          "kms:CreateGrant"
        ]
        Resource = "*"
      }
    ]
  })
}
# alias a stable name for the key
resource "aws_kms_alias" "eks" {
  count = var.cluster_encryption_enabled ? 1 : 0
  name          = "alias/${local.name}-eks"
  target_key_id = aws_kms_key.eks[0].key_id
}
module "eks" {
  source = "git::https://github.com/Johnson9393/aws-eks-module.git?ref=v1.1.0"
  env           = var.environment
  cluster_name  = local.name
  cluster_version = var.cluster_version
  vpc_id             = data.terraform_remote_state.network.outputs.vpc_id
  private_subnet_ids = data.terraform_remote_state.network.outputs.private_subnet_ids
  endpoint_private_access = var.endpoint_private_access
  endpoint_public_access  = var.endpoint_public_access
  public_access_cidrs     = var.public_access_cidrs
  cluster_encryption_enabled = var.cluster_encryption_enabled
  cluster_encryption_key_arn = var.cluster_encryption_enabled ? aws_kms_key.eks[0].arn : null
  cluster_log_retention_days                = var.cluster_log_retention_days
  bootstrap_cluster_creator_admin_permissions = var.bootstrap_cluster_creator_admin_permissions
  access_entries                            = var.access_entries
  eks_nodes = var.eks_nodes
  ami_type  = var.ami_type
  default_tags = local.tags
}