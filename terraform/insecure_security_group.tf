resource "aws_security_group" "insecure_admin_access" {
  name        = "insecure-admin-access-test"
  description = "CI Checkov test only"

  ingress {
    description = "Insecure SSH access from the Internet"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}