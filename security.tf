resource "aws_security_group" "alb" {
  name        = "aws-site-monitoring-alb"
  description = "Security group for the application load balancer"
  vpc_id      = aws_vpc.lab.id
}

resource "aws_security_group" "app" {
  name        = "aws-site-monitoring-app"
  description = "Security group for the private Linux instance"
  vpc_id      = aws_vpc.lab.id
}

variable "laptop_ipv4_cidr" {
  description = "Public IPv4 CIDR allowed to reach the lab load balancer"
  type        = string
}

resource "aws_vpc_security_group_ingress_rule" "alb_https_from_laptop" {
  security_group_id = aws_security_group.alb.id
  description       = "Allow HTTPS from the lab laptop"
  cidr_ipv4         = var.laptop_ipv4_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app_8080" {
  description                  = "Allow the load balancer to reach the app on TCP 8080"
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb_8080" {
  description                  = "Allow the app to receive TCP 8080 from the load balancer"
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
}

resource "aws_security_group" "endpoints" {
  name        = "aws-site-monitoring-endpoints"
  description = "Security group for private VPC endpoints"
  vpc_id      = aws_vpc.lab.id
}

resource "aws_vpc_security_group_egress_rule" "app_to_endpoints_443" {
  description                  = "Allow EC2 to reach VPC endpoints over HTTPS"
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.endpoints.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_app_443" {
  description                  = "Allow HTTPS from the application server"
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}