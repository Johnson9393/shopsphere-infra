aws_region  = "us-east-1"
environment = "dev"

vpc_cidr = "10.10.0.0/16"

need_ngw                = true
need_single_ngw         = true
flow_log_retention_days = 1

public_subnets = [
  { cidr = "10.10.0.0/24", availability_zone = "us-east-1a", prefix = "public-a" },
  { cidr = "10.10.1.0/24", availability_zone = "us-east-1b", prefix = "public-b" },
]

private_subnets = [
  { cidr = "10.10.10.0/24", availability_zone = "us-east-1a", prefix = "private-a" },
  { cidr = "10.10.11.0/24", availability_zone = "us-east-1b", prefix = "private-b" },
]

rds_subnets = [
  { cidr = "10.10.20.0/24", availability_zone = "us-east-1a", prefix = "rds-a" },
  { cidr = "10.10.21.0/24", availability_zone = "us-east-1b", prefix = "rds-b" },
]