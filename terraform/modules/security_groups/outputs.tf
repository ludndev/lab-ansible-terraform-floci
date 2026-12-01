output "by_role" {
  description = "Security group ID for each role (web, app)."
  value = {
    web = aws_security_group.web.id
    app = aws_security_group.app.id
  }
}
