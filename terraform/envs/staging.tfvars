# Environment: staging - same code, different values: two web nodes, its own network range.
# Proves the point: environments differ by DATA, never by copy-pasted code.
vpc_cidr      = "10.30.0.0/16"
admin_cidrs   = ["172.17.0.1/32"]
app_port      = 8080
instance_type = "t3.medium"

instances = {
  "web-01" = { role = "web" }
  "web-02" = { role = "web" }
  "app-01" = { role = "app" }
}
