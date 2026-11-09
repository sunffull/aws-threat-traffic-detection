resource "aws_vpc" "internal" {
  #checkov:skip=CKV2_AWS_11: WBS 3.2 작업 완료 후 해소 예정
  cidr_block = "10.1.0.0/16"

  # 내부망에서 AWS 제공 DNS를 사용해 S3 서비스 이름을 해석한다.
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "internal-vpc"
  }
}

# checkov 대응 - 기본 보안그룹 제거
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.internal.id

  ingress = []
  egress  = []

  tags = {
    Name = "internal-default-security-group"
  }
}

resource "aws_subnet" "private_2a" {
  vpc_id            = aws_vpc.internal.id
  cidr_block        = "10.1.1.0/24"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "internal-private-subnet-2a"
  }
}

resource "aws_subnet" "private_2c" {
  vpc_id            = aws_vpc.internal.id
  cidr_block        = "10.1.2.0/24"
  availability_zone = "${var.aws_region}c"

  tags = {
    Name = "internal-private-subnet-2c"
  }
}

resource "aws_subnet" "transit_2a" {
  vpc_id            = aws_vpc.internal.id
  cidr_block        = "10.1.3.0/28"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "internal-transit-subnet-2a"
  }
}

resource "aws_subnet" "transit_2c" {
  vpc_id            = aws_vpc.internal.id
  cidr_block        = "10.1.4.0/28"
  availability_zone = "${var.aws_region}c"

  tags = {
    Name = "internal-transit-subnet-2c"
  }
}
