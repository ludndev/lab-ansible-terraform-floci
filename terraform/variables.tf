# =============================================================================
# variables.tf - The knobs of the environment.
# -----------------------------------------------------------------------------
# Every value that changes between environments (dev, staging, prod) is a
# variable. The values themselves live in envs/<env>.tfvars.
# `validation` blocks reject bad input BEFORE anything is created.
# =============================================================================

variable "aws_region" {
  description = "AWS region to deploy into (Floci emulates them all)."
  type        = string
  default     = "us-east-1"
}

variable "floci_endpoint" {
  description = "URL of the Floci AWS emulator."
  type        = string
  default     = "http://localhost:4566"
}

variable "project" {
  description = "Short project name, used as a prefix for resource names."
  type        = string
  default     = "zt-lab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.project))
    error_message = "project must be 3-21 chars: lowercase letters, digits and dashes."
  }
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC (the private network of this environment)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR, e.g. 10.20.0.0/16."
  }
}

variable "admin_cidrs" {
  description = <<-EOT
    CIDRs allowed to reach SSH (port 22). Zero Trust: never 0.0.0.0/0.
    With Floci, SSH reaches the instances through Docker port publishing, so the
    source address is the Docker bridge gateway (usually 172.17.0.1/32, check with
    `make doctor`). On real AWS this would be your VPN / bastion / office IP.
  EOT
  type        = list(string)

  validation {
    condition     = !contains(var.admin_cidrs, "0.0.0.0/0")
    error_message = "Opening SSH to the whole Internet (0.0.0.0/0) is forbidden."
  }
}

variable "app_port" {
  description = "TCP port of the internal application service (app tier)."
  type        = number
  default     = 8080

  validation {
    condition     = var.app_port > 1024 && var.app_port < 65536
    error_message = "app_port must be an unprivileged port (1025-65535)."
  }
}

variable "instance_type" {
  description = "EC2 instance type (Floci maps it to CPU/memory limits on the container)."
  type        = string
  default     = "t3.small"
}

variable "ami_id" {
  description = "AMI to boot. ami-lab-ubuntu2404 is defined in floci/image-catalog.yaml."
  type        = string
  default     = "ami-lab-ubuntu2404"
}

variable "instances" {
  description = <<-EOT
    Map of instances to create. Key = hostname, value.role = Ansible group (web | app).
    Add an entry here and Terraform creates the machine; Ansible picks it up automatically.
  EOT
  type = map(object({
    role = string
  }))

  validation {
    condition     = alltrue([for i in values(var.instances) : contains(["web", "app"], i.role)])
    error_message = "Each instance role must be either \"web\" or \"app\"."
  }
}
