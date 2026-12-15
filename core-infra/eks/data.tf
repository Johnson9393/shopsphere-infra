data "aws_caller_identity" "current" {}

data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = "shopsphere-tfstate-nonprod-use1"
    key    = "core-infra/${var.environment}/network/terraform.tfstate"
    region = var.aws_region
  }
}