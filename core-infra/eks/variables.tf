variable "aws_region" {
  type = string
}

variable "environment" {
  type = string
}

variable "cluster_version" {
  type = string
}

variable "endpoint_private_access" {
  type = bool
}

variable "endpoint_public_access" {
  type = bool
}

variable "public_access_cidrs" {
  type = list(string)
}

variable "cluster_encryption_enabled" {
  type = bool
}

variable "cluster_log_retention_days" {
  type = number
}

variable "bootstrap_cluster_creator_admin_permissions" {
  type = bool
}

variable "access_entries" {
  type = map(object({
    principal_arn = string
    policy        = string
    scope_type    = string
    namespaces    = optional(list(string), [])
  }))
}

variable "eks_nodes" {
  type = map(object({
    instance_type       = string
    desired_size        = number
    min_size            = number
    max_size            = number
    kubernetes_version = string
  }))
}

variable "ami_type" {
  type = string
}