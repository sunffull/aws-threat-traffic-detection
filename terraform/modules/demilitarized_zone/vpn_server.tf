data "aws_ami" "ubuntu" {
  # ubuntu 공식 배포사의 계정 ID
  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028"]
  }
}

resource "aws_instance" "vpn_server" {
  #checkov:skip=CKV_AWS_126: 추가 과금 방지를 위해 EC2 상세 모니터링 미사용

  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  subnet_id     = aws_subnet.public.id
  ebs_optimized = true

  vpc_security_group_ids = [aws_security_group.vpn_server.id]
  iam_instance_profile   = aws_iam_instance_profile.vpn_server.name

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
    kms_key_id  = var.kms_key_arn

    tags = {
      Name = "dmz-vpn-server-root-volume"
    }
  }

  tags = {
    Name = "dmz-vpn-server"
  }
}

resource "aws_eip" "vpn_server" {
  domain = "vpc"

  tags = {
    Name = "dmz-vpn-server-eip"
  }
}

resource "aws_eip_association" "vpn_server" {
  allocation_id = aws_eip.vpn_server.id
  instance_id   = aws_instance.vpn_server.id

  depends_on = [aws_internet_gateway.dmz]
}
