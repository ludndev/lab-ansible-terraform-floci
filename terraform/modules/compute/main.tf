# =============================================================================
# Module: compute - the EC2 instances (in Floci: one Docker container each).
# -----------------------------------------------------------------------------
# `for_each` over a map = one instance per entry. Adding "web-03" to the tfvars
# creates exactly one new machine; nothing else is touched.
# =============================================================================

resource "aws_instance" "this" {
  for_each = var.instances

  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  key_name               = var.key_name # public key injected into /root/.ssh/authorized_keys at boot
  vpc_security_group_ids = [var.security_group_ids[each.value.role]]

  # Zero Trust on the metadata service: IMDSv2 only (session tokens required).
  # Blocks the classic SSRF -> "steal the instance credentials" attack.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Disk encryption at rest: on real AWS add `root_block_device { encrypted = true }`
  # (or enable aws_ebs_encryption_by_default for the whole account).
  # Not set here because Floci has no disks: it would report a permanent drift.
  root_block_device {
    volume_type = "gp3"
    volume_size = 8
  }

  # Cloud-init style bootstrap script, runs once at first boot.
  # Kept minimal on purpose: configuration belongs to Ansible, not to user-data.
  user_data = <<-EOT
    #!/bin/bash
    hostnamectl set-hostname ${each.key} 2>/dev/null || echo ${each.key} > /etc/hostname
    echo "${each.key} provisioned by Terraform for role ${each.value.role}" > /etc/motd
  EOT

  tags = {
    Name = "${var.name}-${each.key}"
    Role = each.value.role # Ansible uses this tag to build its groups
  }
}
