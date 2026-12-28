data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = "shopsphere-tfstate-nonprod-use1"
    key    = "core-infra/${var.environment}/network/terraform.tfstate"
    region = var.aws_region
  }
}

data "terraform_remote_state" "eks" {
  backend = "s3"
  config = {
    bucket = "shopsphere-tfstate-nonprod-use1"
    key    = "core-infra/${var.environment}/eks/terraform.tfstate"
    region = var.aws_region
  }
}

data "aws_caller_identity" "current" {}