# =============================================================================
# secrets.tf - Application secrets live in a secret store, never in Git.
# -----------------------------------------------------------------------------
# Terraform generates a random password and stores it in SSM Parameter Store
# as a SecureString (encrypted with KMS). Ansible reads it at deploy time with
# the amazon.aws.aws_ssm lookup. Nobody copy-pastes it, nobody commits it.
# =============================================================================

resource "random_password" "app_api_token" {
  length  = 32
  special = false
}

resource "aws_ssm_parameter" "app_api_token" {
  name        = "/${var.project}/${terraform.workspace}/app/api_token"
  description = "Shared token the web tier presents to the app tier"
  type        = "SecureString"
  value       = random_password.app_api_token.result
}
