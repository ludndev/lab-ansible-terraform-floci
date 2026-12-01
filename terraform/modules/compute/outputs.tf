output "instances" {
  description = "Per-host details consumed by the Ansible inventory generator."
  value = {
    for host, inst in aws_instance.this : host => {
      id         = inst.id
      role       = var.instances[host].role
      private_ip = inst.private_ip
    }
  }
}
