variable "name" {
  description = "Name prefix for the security groups."
  type        = string
}

variable "vpc_id" {
  description = "VPC in which the security groups are created."
  type        = string
}

variable "admin_cidrs" {
  description = "CIDRs allowed to SSH into the instances."
  type        = list(string)
}

variable "app_port" {
  description = "Port of the app tier, reachable from the web tier only."
  type        = number
}
