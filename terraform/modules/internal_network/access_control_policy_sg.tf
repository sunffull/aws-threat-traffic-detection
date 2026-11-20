# 기본 보안 그룹의 허용 규칙을 제거한다.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.internal.id

  ingress = []
  egress  = []

  tags = {
    Name = "internal-default-security-group"
  }
}

data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.aws_region}.s3"
}

# 웹서버 보안 그룹
resource "aws_security_group" "web_server" {
  vpc_id      = aws_vpc.internal.id
  description = "Internal web server access"

  tags = {
    Name = "internal-web-server-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_sg_ingress_http" {
  #checkov:skip=CKV_AWS_260: HTTP 인바운드는 ALB 보안 그룹으로 제한되어 있으나 Checkov에서 referenced_security_group_id를 인식하지 못해 오탐 발생.

  security_group_id = aws_security_group.web_server.id
  description       = "HTTP from ALB"

  referenced_security_group_id = aws_security_group.web_server_alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80

  tags = {
    Name = "internal-web-server-sg-ingress-http"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_sg_ingress_https" {
  security_group_id = aws_security_group.web_server.id
  description       = "HTTPS from ALB"

  referenced_security_group_id = aws_security_group.web_server_alb.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443

  tags = {
    Name = "internal-web-server-sg-ingress-https"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_sg_ingress_ssh" {
  security_group_id = aws_security_group.web_server.id
  description       = "SSH from management VPN clients"

  # VPN 사용자 /16 대역의 첫 /24를 관리용으로 사용한다.
  cidr_ipv4   = cidrsubnet(var.vpn_client_cidr_block, 8, 0)
  ip_protocol = "tcp"
  from_port   = 22
  to_port     = 22

  tags = {
    Name = "internal-web-server-sg-ingress-ssh"
  }
}

resource "aws_vpc_security_group_egress_rule" "web_server_sg_egress_s3" {
  security_group_id = aws_security_group.web_server.id
  description       = "HTTPS to S3"

  prefix_list_id = data.aws_prefix_list.s3.id
  ip_protocol    = "tcp"
  from_port      = 443
  to_port        = 443

  tags = {
    Name = "internal-web-server-sg-egress-s3"
  }
}

resource "aws_vpc_security_group_egress_rule" "web_server_sg_egress_install" {
  # install_mode = true 에서만 인터넷 HTTP·HTTPS를 허용한다.
  for_each = var.install_mode ? {
    http  = 80
    https = 443
  } : {}

  security_group_id = aws_security_group.web_server.id
  description       = "Internet ${upper(each.key)} during installation"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = each.value
  to_port     = each.value

  tags = {
    Name = "internal-web-server-sg-egress-install-${each.key}"
  }
}

# ALB 보안 그룹
resource "aws_security_group" "web_server_alb" {
  vpc_id      = aws_vpc.internal.id
  description = "Internal web ALB access"

  tags = {
    Name = "internal-web-server-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_alb_sg_ingress_http" {
  security_group_id = aws_security_group.web_server_alb.id
  description       = "HTTP from VPN clients"

  cidr_ipv4   = var.vpn_client_cidr_block
  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  tags = {
    Name = "internal-web-server-alb-sg-ingress-http"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_alb_sg_ingress_https" {
  security_group_id = aws_security_group.web_server_alb.id
  description       = "HTTPS from VPN clients"

  cidr_ipv4   = var.vpn_client_cidr_block
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  tags = {
    Name = "internal-web-server-alb-sg-ingress-https"
  }
}

resource "aws_vpc_security_group_egress_rule" "web_server_alb_sg_egress_http" {
  security_group_id = aws_security_group.web_server_alb.id
  description       = "HTTP to web server"

  referenced_security_group_id = aws_security_group.web_server.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80

  tags = {
    Name = "internal-web-server-alb-sg-egress-http"
  }
}

resource "aws_vpc_security_group_egress_rule" "web_server_alb_sg_egress_https" {
  security_group_id = aws_security_group.web_server_alb.id
  description       = "HTTPS to web server"

  referenced_security_group_id = aws_security_group.web_server.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443

  tags = {
    Name = "internal-web-server-alb-sg-egress-https"
  }
}
