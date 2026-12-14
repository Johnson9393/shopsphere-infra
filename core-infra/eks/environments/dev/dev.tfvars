aws_region  = "us-east-1"
environment = "dev"

cluster_version = "1.33"

endpoint_private_access = true
endpoint_public_access  = true
public_access_cidrs     = ["0.0.0.0/0"]

cluster_encryption_enabled = true
cluster_log_retention_days = 1

bootstrap_cluster_creator_admin_permissions = false

access_entries = {
  nonprod_admin = {
    principal_arn = "arn:aws:iam::071138597726:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_NonProd_Admin_0f76ca6edf22feb8"
    policy        = "AmazonEKSClusterAdminPolicy"
    scope_type    = "cluster"
  }
}

eks_nodes = {
  application = {
    instance_type       = "t3.small"
    desired_size        = 1
    min_size            = 1
    max_size            = 2
    kubernetes_version = "1.33"
  }
}

ami_type = "AL2023_x86_64_STANDARD"