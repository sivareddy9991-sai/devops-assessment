output "db_endpoint" {
  description = "Connection endpoint for the database (host:port)"
  value       = aws_db_instance.this.endpoint
}

output "db_address" {
  description = "Hostname of the database, without the port"
  value       = aws_db_instance.this.address
}

output "db_port" {
  description = "Port the database listens on"
  value       = aws_db_instance.this.port
}

output "db_name" {
  description = "Name of the initial database"
  value       = aws_db_instance.this.db_name
}