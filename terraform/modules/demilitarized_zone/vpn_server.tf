data "aws_ami" "ubuntu" {
  # ubuntu 공식 배포사의 계정 ID
  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028"]
  }
}

resource "aws_instance" "vpn" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  subnet_id     = aws_subnet.public.id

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
      Name = "dmz-vpn-root-volume"
    }
  }

  tags = {
    Name = "dmz-vpn-server"
  }
}
