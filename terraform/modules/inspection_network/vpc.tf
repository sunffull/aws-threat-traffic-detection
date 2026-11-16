resource "aws_vpc" "inspection" {
  #checkov:skip=CKV2_AWS_11: Checkov가 VPC와 Flow Logs의 모듈 간 연결을 인식하지 못해 오탐

  cidr_block = "10.2.0.0/16"

  tags = {
    Name = "inspection-vpc"
  }
}

resource "aws_subnet" "transit" {
  vpc_id            = aws_vpc.inspection.id
  cidr_block        = "10.2.1.0/28"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "inspection-transit-subnet"
  }
}

resource "aws_subnet" "firewall" {
  vpc_id            = aws_vpc.inspection.id
  cidr_block        = "10.2.2.0/28"
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "inspection-firewall-subnet"
  }
}
