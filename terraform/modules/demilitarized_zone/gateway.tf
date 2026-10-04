resource "aws_internet_gateway" "dmz" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-internet-gateway"
  }
}

resource "aws_eip" "dmz" {
  domain = "vpc"

  tags = {
    Name = "dmz-nat-eip"
  }
}

resource "aws_nat_gateway" "dmz" {
  allocation_id     = aws_eip.dmz.id
  subnet_id         = aws_subnet.public.id
  connectivity_type = "public"

  depends_on = [ aws_internet_gateway.dmz ]

  tags = {
    Name = "dmz-nat-gateway"
  }
}