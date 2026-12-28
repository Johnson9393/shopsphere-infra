module "db" {
  source = "git::https://github.com/Johnson9393/aws-aurora-module.git?ref=v1.1.0"

  env = var.environment

  vpc_id         = data.terraform_remote_state.network.outputs.vpc_id
  rds_subnet_ids = data.terraform_remote_state.network.outputs.rds_subnet_ids

  allowed_security_group_ids = [
    data.terraform_remote_state.eks.outputs.cluster_security_group_id
  ]

  engine_version           = var.engine_version
  instances                = var.instances
  backup_retention_period  = var.backup_retention_period
  skip_final_snapshot      = var.skip_final_snapshot
  deletion_protection      = var.deletion_protection
  apply_immediately        = var.apply_immediately
  default_tags             = local.tags
}