# =============================================================================
# Module: network - the private network of one environment.
# -----------------------------------------------------------------------------
# VPC (isolated network) -> subnet -> Internet gateway -> route table.
# Each environment gets its own VPC: dev can never talk to staging by accident
# (segmentation, a core Zero Trust principle).
# =============================================================================

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name}-vpc" }
}

# One subnet is enough for the lab. In production: public subnets for load
# balancers, private subnets (no Internet route) for app and databases.
resource "aws_subnet" "main" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1) # e.g. 10.20.1.0/24
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = false # no public IP unless explicitly requested

  tags = { Name = "${var.name}-subnet-main" }
}

# Internet gateway: lets instances reach package mirrors (apt) for updates.
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-igw" }
}

resource "aws_route_table" "main" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = { Name = "${var.name}-rt-main" }
}

resource "aws_route_table_association" "main" {
  subnet_id      = aws_subnet.main.id
  route_table_id = aws_route_table.main.id
}
