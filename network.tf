locals {
  vpc_cidr = "10.42.0.0/16"

  subnet_numbers = {
    public_a  = 0
    public_b  = 1
    private_a = 10
    private_b = 11
  }

  subnet_cidrs = {
    for name, number in local.subnet_numbers :
    name => cidrsubnet(local.vpc_cidr, 8, number)
  }
}

resource "aws_vpc" "lab" {
  cidr_block = local.vpc_cidr

  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "aws-site-monitoring-lab"
  }
}

locals {
  subnet_zones = {
    public_a  = "us-east-1a"
    private_a = "us-east-1a"
    public_b  = "us-east-1b"
    private_b = "us-east-1b"
  }
}

resource "aws_subnet" "lab" {
  for_each = local.subnet_cidrs

  vpc_id            = aws_vpc.lab.id
  cidr_block        = each.value
  availability_zone = local.subnet_zones[each.key]

  tags = {
    Name = "aws-site-monitoring-${each.key}"
  }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id

  tags = {
    Name = "aws-site-monitoring-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }

  tags = {
    Name = "aws-site-monitoring-public"
  }
}

resource "aws_route_table_association" "public" {
  for_each = toset(["public_a", "public_b"])

  subnet_id      = aws_subnet.lab[each.key].id
  route_table_id = aws_route_table.public.id
}