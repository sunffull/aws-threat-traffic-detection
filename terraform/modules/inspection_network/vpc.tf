resource "aws_vpc" "inspection" {
  cidr_block = "10.2.0.0/16"

  tags = {
    Name = "inspection-vpc"
  }
}

# checkov 대응 - 기본 보안그룹 제거
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.inspection.id

  ingress = []
  egress  = []

  tags = {
    Name = "inspection-default-security-group"
  }
}

resource "aws_subnet" "transit" {
  vpc_id            = aws_vpc.inspection.id
  cidr_block        = "10.2.1.0/28"
  availability_zone = "ap-northeast-2a"

  tags = {
    Name = "inspection-transit-subnet"
  }
}

resource "aws_subnet" "firewall" {
  vpc_id            = aws_vpc.inspection.id
  cidr_block        = "10.2.2.0/28"
  availability_zone = "ap-northeast-2a"

  tags = {
    Name = "inspection-firewall-subnet"
  }
}
