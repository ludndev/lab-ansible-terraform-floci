# Environment: dev - smallest footprint, one web + one app instance.
# Usage: make tf-apply ENV=dev   (selects the "dev" workspace and this file)
vpc_cidr      = "10.20.0.0/16"
admin_cidrs   = ["172.17.0.1/32"] # the Docker host itself = our only "admin workstation" (see README)
app_port      = 8080
instance_type = "t3.small"

instances = {
  "web-01" = { role = "web" }
  "app-01" = { role = "app" }
  "app-02" = { role = "app" }
}
