module "network" {
  source = "git::https://github.com/Johnson9393/aws-vpc-module.git?ref=v1.3.0"

  vpc_name   = local.name
  vpc_cidr   = var.vpc_cidr
  aws_region = var.aws_region

  need_ngw        = var.need_ngw
  need_single_ngw = var.need_single_ngw

  flow_log_retention_days = var.flow_log_retention_days

  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets
  rds_subnets     = var.rds_subnets

  default_tags = local.tags
}