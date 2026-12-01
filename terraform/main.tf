# =============================================================================
# main.tf - Wires the modules together for one environment.
# -----------------------------------------------------------------------------
# Read it top to bottom, it is the "architecture diagram" in code:
#   network -> security groups -> SSH key -> instances -> secrets (secrets.tf)
#
# The environment name comes from the Terraform workspace (dev, staging, ...),
# selected by the Makefile: `make tf-apply ENV=staging`.
# =============================================================================

locals {
  # e.g. "zt-lab-dev". Every resource name starts with it: easy to find, easy to clean.
  name = "${var.project}-${terraform.workspace}"
}

module "network" {
  source = "./modules/network"

  name       = local.name
  vpc_cidr   = var.vpc_cidr
  aws_region = var.aws_region
}

module "security_groups" {
  source = "./modules/security_groups"

  name        = local.name
  vpc_id      = module.network.vpc_id
  admin_cidrs = var.admin_cidrs
  app_port    = var.app_port
}

# ---------------------------------------------------------------- SSH key ---
# Terraform generates the key pair: no human ever handles a shared key.
# The PUBLIC key goes to AWS (injected into instances), the PRIVATE key is
# written locally with 0600 permissions for Ansible's FIRST connection only.
# After hardening, Ansible connects as a named admin user, root is disabled.
# NOTE: the private key also lives in the Terraform state -> the state is a
# secret and must be stored encrypted (see backend.tf.example).
resource "tls_private_key" "bootstrap" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "bootstrap" {
  key_name   = "${local.name}-bootstrap"
  public_key = tls_private_key.bootstrap.public_key_openssh
}

resource "local_sensitive_file" "bootstrap_private_key" {
  filename        = "${path.root}/../.secrets/${terraform.workspace}/bootstrap_ed25519"
  content         = tls_private_key.bootstrap.private_key_openssh
  file_permission = "0600"
}

# The public half, installed by Ansible for the "ops" admin account.
resource "local_file" "bootstrap_public_key" {
  filename        = "${path.root}/../.secrets/${terraform.workspace}/bootstrap_ed25519.pub"
  content         = tls_private_key.bootstrap.public_key_openssh
  file_permission = "0644"
}

module "compute" {
  source = "./modules/compute"

  name               = local.name
  instances          = var.instances
  ami_id             = var.ami_id
  instance_type      = var.instance_type
  subnet_id          = module.network.subnet_id
  key_name           = aws_key_pair.bootstrap.key_name
  security_group_ids = module.security_groups.by_role
}
