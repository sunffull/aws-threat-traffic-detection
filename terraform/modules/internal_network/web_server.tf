data "aws_ami" "ubuntu" {
  # ubuntu 공식 배포사의 계정 ID
  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028"]
  }
}

resource "aws_instance" "web_server" {
  #checkov:skip=CKV_AWS_126: 추가 과금 방지를 위해 EC2 상세 모니터링 미사용
  #checkov:skip=CKV2_AWS_41: WBS 3.1에 따라 웹앱 침해 시 AWS 자격 증명 노출을 막기 위해 IAM 역할 미사용

  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.medium"
  subnet_id     = aws_subnet.private_2a.id
  ebs_optimized = true

  vpc_security_group_ids = [aws_security_group.web_server.id]

  associate_public_ip_address = false

  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_endpoint = "enabled"
    # 시나리오 4 전용: IMDSv1 허용을 Checkov가 탐지하는지 검증한다. 배포·병합 금지.
    http_tokens = "optional"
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
