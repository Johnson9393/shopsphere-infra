terraform {
  required_version = ">= 1.12.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "shopsphere-tfstate-nonprod-use1"
    key          = "bootstrap/nonprod/state/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"
}

# import {
#   to = aws_s3_bucket.this
#   id = "shopsphere-tfstate-nonprod-use1"
# }

resource "aws_s3_bucket" "this" {
  bucket = "shopsphere-tfstate-nonprod-use1"
}

# import {
#   to = aws_s3_bucket_versioning.this
#   id = "shopsphere-tfstate-nonprod-use1"
# }

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

# import {
#   to = aws_s3_bucket_server_side_encryption_configuration.this
#   id = "shopsphere-tfstate-nonprod-use1"
# }

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

    bucket_key_enabled       = true
    blocked_encryption_types = ["SSE-C"]
  }
}

# import {
#   to = aws_s3_bucket_public_access_block.this
#   id = "shopsphere-tfstate-nonprod-use1"
# }

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# import {
#   to = aws_s3_bucket_ownership_controls.this
#   id = "shopsphere-tfstate-nonprod-use1"
# }

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}