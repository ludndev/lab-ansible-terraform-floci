# =============================================================================
# providers.tf - Point the AWS provider at Floci instead of real AWS.
# -----------------------------------------------------------------------------
# This is the ONLY file that knows we are not on real AWS. Remove the
# `endpoints` block and the skip_* flags, use real credentials, and the very
# same code would target a real AWS account.
# =============================================================================
provider "aws" {
  region = var.aws_region

  # Floci accepts any credentials; "test"/"test" is the convention.
  # On real AWS: NEVER put credentials in code - use SSO / environment / IAM roles.
  access_key = "test"
  secret_key = "test"

  # Real AWS checks we must skip against an emulator.
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  skip_region_validation      = true

  # Every service we use must be routed to Floci.
  endpoints {
    ec2 = var.floci_endpoint
    ssm = var.floci_endpoint
    sts = var.floci_endpoint
    iam = var.floci_endpoint
    kms = var.floci_endpoint
  }

  # Tags automatically applied to EVERY resource: who owns it, which env, managed by what.
  # Traceability is a Zero Trust principle too.
  default_tags {
    tags = {
      Project     = var.project
      Environment = terraform.workspace
      ManagedBy   = "terraform"
    }
  }
}
