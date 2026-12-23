resource "tls_private_key" "lab" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "lab" {
  private_key_pem = tls_private_key.lab.private_key_pem

  subject {
    common_name  = "heartbeat.test"
    organization = "AWS Site Monitoring Lab"
  }

  dns_names = ["heartbeat.test"]

  validity_period_hours = 720

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth"
  ]
}

resource "aws_acm_certificate" "lab" {
  private_key      = tls_private_key.lab.private_key_pem
  certificate_body = tls_self_signed_cert.lab.cert_pem

  tags = {
    Name = "aws-site-monitoring-cert"
  }
}

output "lab_certificate_pem" {
  value = tls_self_signed_cert.lab.cert_pem
}