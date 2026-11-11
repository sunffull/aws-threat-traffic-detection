resource "aws_vpc" "internal" {
  cidr_block = "10.1.0.0/16"

  tags = {
    Name = "internal-vpc"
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
