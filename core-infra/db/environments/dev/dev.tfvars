aws_region  = "us-east-1"
environment = "dev"

engine_version = "15.10"

instances = {
  writer = {
    instance_class = "db.t3.medium"
    promotion_tier = 1
  }
  reader = {
    instance_class = "db.t3.medium"
    promotion_tier = 2
  }
}

backup_retention_period = 1
skip_final_snapshot     = true
deletion_protection     = false
apply_immediately       = true