resource "aws_security_group" "alb_sg" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_sg_ingress_http" {
  security_group_id = aws_security_group.alb_sg.id

  cidr_ipv4   = var.vpn_client_cidr_block
  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  tags = {
    Name = "internal-alb-sg-ingress-http"
  }
}

resource "aws_vpc_security_group_egress_rule" "alb_sg_egress_http" {
  security_group_id = aws_security_group.alb_sg.id

  referenced_security_group_id = aws_security_group.web_server_sg.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80

  tags = {
    Name = "internal-alb-sg-egress-http"
  }
}
