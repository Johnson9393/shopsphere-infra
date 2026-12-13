locals {
  name = "${var.environment}-shopsphere"

  tags = {
    Project     = "shopsphere"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}