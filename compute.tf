data "aws_ssm_parameter" "amazon_linux" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

output "amazon_linux_ami" {
  value = aws_instance.app.ami
}

resource "aws_instance" "app" {
  ami                         = "ami-077b05da33b42e8ba"
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.lab["private_a"].id
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.app.name
  user_data = replace(templatefile("${path.module}/user_data.sh.tftpl", {
    receiver_b64 = filebase64("${path.module}/app/receiver.py")
  }), "\r\n", "\n")

  user_data_replace_on_change = true

  tags = {
    Name = "aws-site-monitoring-app"
  }
}