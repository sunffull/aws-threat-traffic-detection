resource "aws_vpc" "inspection" {
  #checkov:skip=CKV2_AWS_11: WBS 3.2 작업 완료 후 해소 예정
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
