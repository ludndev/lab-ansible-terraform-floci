# =============================================================================
# versions.tf - Which Terraform and which providers this project needs.
# -----------------------------------------------------------------------------
# Why pin? Two developers running `terraform init` a month apart must get the
# same provider behaviour. `~> 6.70` means ">= 6.70, < 7.0" (minor updates only).
# The exact versions chosen are recorded in .terraform.lock.hcl (commit it!).
# =============================================================================
terraform {
  required_version = ">= 1.10.0" # Floci's Terraform compatibility suite targets 1.10+

  required_providers {
    # AWS provider: talks to the AWS API... or to Floci, which speaks the same API.
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.70"
    }
    # TLS provider: generates the SSH key pair (no key is ever copy-pasted by hand).
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.4"
    }
    # Random provider: generates the application secret stored in SSM.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    # Local provider: writes the private key file used by Ansible.
    local = {
      source  = "hashicorp/local"
      version = "~> 2.9"
    }
  }

  # State storage. Locally for the lab (one state file per workspace = per environment).
  # In a team you would store it remotely with locking - see backend.tf.example.
}
