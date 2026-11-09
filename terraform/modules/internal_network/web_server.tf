data "aws_ami" "ubuntu" {
  # ubuntu 공식 배포사의 계정 ID
  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028"]
  }
}

data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.aws_region}.s3"
}

resource "aws_instance" "web_server" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.medium"
  subnet_id     = aws_subnet.private_2a.id

  vpc_security_group_ids = [aws_security_group.web_server_sg.id]

  associate_public_ip_address = false

  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"

    tags = {
      Name = "internal-web-server-root-volume"
    }
  }

  tags = {
    Name = "internal-web-server"
  }
}

resource "aws_security_group" "web_server_sg" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-web-server-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_sg_ingress_http" {
  security_group_id = aws_security_group.web_server_sg.id

  # 이 속성에 지정한 sg가 적용된 리소스를 출발지로 하는 인바운드 트래픽 허용
  referenced_security_group_id = aws_security_group.alb_sg.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80

  tags = {
    Name = "internal-web-server-sg-ingress-http"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_sg_ingress_ssh" {
  security_group_id = aws_security_group.web_server_sg.id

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
  security_group_id = aws_security_group.web_server_sg.id

  prefix_list_id = data.aws_prefix_list.s3.id
  ip_protocol    = "tcp"
  from_port      = 443
  to_port        = 443

  tags = {
    Name = "internal-web-server-sg-egress-s3"
  }
}

# install_mode = true 에서만 인터넷 HTTP·HTTPS를 허용한다.
resource "aws_vpc_security_group_egress_rule" "web_server_sg_egress_install" {
  for_each = var.install_mode ? {
    http  = 80
    https = 443
  } : {}

  security_group_id = aws_security_group.web_server_sg.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = each.value
  to_port     = each.value

  tags = {
    Name = "internal-web-server-sg-egress-install-${each.key}"
  }
}
