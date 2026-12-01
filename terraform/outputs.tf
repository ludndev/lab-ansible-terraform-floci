# =============================================================================
# outputs.tf - What Terraform hands over to the next tool (Ansible).
# -----------------------------------------------------------------------------
# `terraform output -json` is the contract between provisioning and
# configuration: scripts/gen_inventory.py turns it into an Ansible inventory.
# =============================================================================

output "environment" {
  description = "Environment (= Terraform workspace) these outputs belong to."
  value       = terraform.workspace
}

output "instances" {
  description = "Instances created: hostname => { id, role, private_ip }."
  value       = module.compute.instances
}

output "app_port" {
  description = "Port of the app tier."
  value       = var.app_port
}

output "ssh_private_key_path" {
  description = "Bootstrap SSH key (root, first connection only)."
  value       = abspath(local_sensitive_file.bootstrap_private_key.filename)
}

output "ssm_app_token_name" {
  description = "Name of the SSM parameter holding the app token (the value is never output)."
  value       = aws_ssm_parameter.app_api_token.name
}

output "vpc_id" {
  description = "VPC of this environment."
  value       = module.network.vpc_id
}
