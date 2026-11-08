data "aws_ami" "ubuntu" {
  # ubuntu 공식 배포사의 계정 ID
  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028"]
  }
}

resource "aws_instance" "vpn_server" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  subnet_id     = aws_subnet.public.id

  vpc_security_group_ids = [aws_security_group.vpn_server_sg.id]

  associate_public_ip_address = false

  # VPN 사용자 패킷을 중계할 수 있도록 출발지/목적지 검사를 비활성화한다.
  source_dest_check = false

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
      Name = "dmz-vpn-server-root-volume"
    }
  }

  tags = {
    Name = "dmz-vpn-server"
  }
}

resource "aws_security_group" "vpn_server_sg" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-vpn-server-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpn_server_sg_ingress" {
  security_group_id = aws_security_group.vpn_server_sg.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "udp"
  from_port   = 1194
  to_port     = 1194

  tags = {
    Name = "dmz-vpn-server-sg-ingress"
  }
}

resource "aws_vpc_security_group_egress_rule" "vpn_server_sg_egress" {
  security_group_id = aws_security_group.vpn_server_sg.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"

  tags = {
    Name = "dmz-vpn-server-sg-egress"
  }
}

resource "aws_eip" "vpn_server_eip" {
  domain = "vpc"

  tags = {
    Name = "dmz-vpn-server-eip"
  }
}

resource "aws_eip_association" "vpn_server_eip" {
  allocation_id = aws_eip.vpn_server_eip.id
  instance_id   = aws_instance.vpn_server.id

  depends_on = [aws_internet_gateway.dmz]
}
