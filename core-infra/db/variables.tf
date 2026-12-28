variable "aws_region" {
  type = string
}

variable "environment" {
  type = string
}

variable "engine_version" {
  type = string
}

variable "instances" {
  type = map(object({
    instance_class = string
    promotion_tier = number
  }))
}

variable "backup_retention_period" {
  type = number
}

variable "skip_final_snapshot" {
  type = bool
}

variable "deletion_protection" {
  type = bool
}

variable "apply_immediately" {
  type = bool
}