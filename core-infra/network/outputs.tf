output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.network.private_subnet_ids
}

output "rds_subnet_ids" {
  value = module.network.rds_subnet_ids
}

output "flow_log_bucket_name" {
  value = module.network.flow_log_bucket_name
}