resource "aws_vpc_endpoint" "ssm" {
  for_each = toset([
    "ssm",
    "ssmmessages"
  ])

  vpc_id              = aws_vpc.lab.id
  service_name        = "com.amazonaws.us-east-1.${each.key}"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true

  subnet_ids = [
    aws_subnet.lab["private_a"].id
  ]

  security_group_ids = [
    aws_security_group.endpoints.id
  ]

  tags = {
    Name = "aws-site-monitoring-${each.key}"
  }
}