variable "name" {
  description = "Name prefix for the instances."
  type        = string
}

variable "instances" {
  description = "Map hostname => { role }."
  type        = map(object({ role = string }))
}

variable "ami_id" {
  description = "AMI ID to boot."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
}

variable "subnet_id" {
  description = "Subnet in which instances are launched."
  type        = string
}

variable "key_name" {
  description = "Name of the EC2 key pair used for the initial SSH access."
  type        = string
}

variable "security_group_ids" {
  description = "Map role => security group ID."
  type        = map(string)
}
