# 기본 보안 그룹의 허용 규칙을 제거한다.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.dmz.id

  ingress = []
  egress  = []

  tags = {
    Name = "dmz-default-security-group"
  }
}

# VPN 서버 보안 그룹
resource "aws_security_group" "vpn_server" {
  vpc_id      = aws_vpc.dmz.id
  description = "VPN server access"

  tags = {
    Name = "dmz-vpn-server-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpn_server_sg_ingress" {
  security_group_id = aws_security_group.vpn_server.id
  description       = "OpenVPN UDP 1194"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "udp"
  from_port   = 1194
  to_port     = 1194

  tags = {
    Name = "dmz-vpn-server-sg-ingress"
  }
}

resource "aws_vpc_security_group_egress_rule" "vpn_server_sg_egress" {
  security_group_id = aws_security_group.vpn_server.id
  description       = "All outbound traffic"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"

  tags = {
    Name = "dmz-vpn-server-sg-egress"
  }
}
