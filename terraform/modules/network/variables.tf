variable "name" {
  description = "Name prefix for every resource of this module (e.g. zt-lab-dev)."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
}

variable "aws_region" {
  description = "Region, used to build the availability zone name."
  type        = string
}
