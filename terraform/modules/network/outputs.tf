output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "subnet_id" {
  description = "ID of the main subnet where instances are launched."
  value       = aws_subnet.main.id
}
