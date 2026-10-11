resource "aws_vpc" "dmz" {
  #checkov:skip=CKV2_AWS_11: WBS 3.2 작업 완료 후 해소 예정
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "dmz-vpc"
  }
}

# checkov 대응 - 기본 보안그룹 제거
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.dmz.id

  ingress = []
  egress  = []

  tags = {
    Name = "dmz-default-security-group"
  }
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.dmz.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "dmz-public-subnet"
  }
}

resource "aws_subnet" "transit" {
  vpc_id            = aws_vpc.dmz.id
  cidr_block        = "10.0.2.0/28"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "dmz-transit-subnet"
  }
}
