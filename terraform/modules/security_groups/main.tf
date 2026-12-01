# =============================================================================
# Module: security_groups - the network firewall of the cloud (layer 1 of defence).
# -----------------------------------------------------------------------------
# Zero Trust rules applied here:
#   * Deny by default  : a security group allows NOTHING inbound unless a rule says so.
#   * Least privilege  : each tier only opens what it needs.
#   * Identity-based   : the app tier trusts the *web security group*, not an IP range.
#                        If a new web server appears, it is trusted automatically;
#                        anything else is refused even inside the same VPC.
#
#   Admin (SSH, admin_cidrs) ──22──► web ──app_port──► app
#   Internet ──────────────80──────► web       (app is never exposed)
#
# With FLOCI_NETWORK_SECURITY_GROUP_ENFORCEMENT_ENABLED=true, Floci really
# enforces these rules with nftables in each instance's network namespace.
# =============================================================================

# ---------------------------------------------------------------- web tier ---
resource "aws_security_group" "web" {
  name        = "${var.name}-web"
  description = "Web tier: HTTP from anywhere, SSH from admins only"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-web", Tier = "web" }
}

resource "aws_vpc_security_group_ingress_rule" "web_http" {
  security_group_id = aws_security_group.web.id
  description       = "Public HTTP"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "web_ssh" {
  for_each = toset(var.admin_cidrs)

  security_group_id = aws_security_group.web.id
  description       = "SSH from admin network ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = each.value
}

# ---------------------------------------------------------------- app tier ---
resource "aws_security_group" "app" {
  name        = "${var.name}-app"
  description = "App tier: app port from web tier only, SSH from admins only"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-app", Tier = "app" }
}

resource "aws_vpc_security_group_ingress_rule" "app_from_web" {
  security_group_id            = aws_security_group.app.id
  description                  = "App port, only from members of the web security group"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.web.id
  # Floci quirk: it returns the referenced group as "<account>/<sg-id>", which
  # Terraform sees as a permanent diff. Remove this lifecycle block on real AWS.
  lifecycle {
    ignore_changes = [referenced_security_group_id]
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_ssh" {
  for_each = toset(var.admin_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "SSH from admin network ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = each.value
}

# ------------------------------------------------------------ egress (both) ---
# Outbound: HTTP/HTTPS for package updates + DNS, and web -> app on app_port.
# Real Zero Trust would go further (egress proxy, allow-listed destinations).
resource "aws_vpc_security_group_egress_rule" "updates" {
  for_each = {
    for pair in setproduct(["web", "app"], [
      { port = 80, proto = "tcp" },
      { port = 443, proto = "tcp" },
      { port = 53, proto = "udp" },
      { port = 53, proto = "tcp" },
    ]) : "${pair[0]}-${pair[1].proto}-${pair[1].port}" => { sg = pair[0], port = pair[1].port, proto = pair[1].proto }
  }

  security_group_id = each.value.sg == "web" ? aws_security_group.web.id : aws_security_group.app.id
  description       = "Outbound ${each.value.proto}/${each.value.port} (updates, DNS)"
  ip_protocol       = each.value.proto
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "web_to_app" {
  security_group_id            = aws_security_group.web.id
  description                  = "Web tier may call the app tier"
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
  referenced_security_group_id = aws_security_group.app.id
  # Floci quirk: it returns the referenced group as "<account>/<sg-id>", which
  # Terraform sees as a permanent diff. Remove this lifecycle block on real AWS.
  lifecycle {
    ignore_changes = [referenced_security_group_id]
  }
}
