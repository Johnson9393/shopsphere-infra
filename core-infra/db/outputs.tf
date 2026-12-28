output "cluster_id" {
  value = module.db.cluster_id
}

output "writer_endpoint" {
  value = module.db.writer_endpoint
}

output "reader_endpoint" {
  value = module.db.reader_endpoint
}

output "port" {
  value = module.db.port
}

output "database_name" {
  value = module.db.database_name
}

output "master_username" {
  value = module.db.master_username
}

output "master_user_secret_arn" {
  value = module.db.master_user_secret_arn
}

output "security_group_id" {
  value = module.db.security_group_id
}