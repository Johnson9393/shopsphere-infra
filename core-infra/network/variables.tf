variable "aws_region" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "need_ngw" {
  type = bool
}

variable "need_single_ngw" {
  type = bool
}

variable "flow_log_retention_days" {
  type = number
}

variable "public_subnets" {
  type = list(object({
    cidr              = string
    availability_zone = string
    prefix            = string
  }))
}

variable "private_subnets" {
  type = list(object({
    cidr              = string
    availability_zone = string
    prefix            = string
  }))
}

variable "rds_subnets" {
  type = list(object({
    cidr              = string
    availability_zone = string
    prefix            = string
  }))
}