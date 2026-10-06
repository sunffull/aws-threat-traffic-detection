resource "aws_route_table" "private_2a" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-private-route-table-2a"
  }
}

resource "aws_route_table_association" "private_2a" {
  subnet_id      = aws_subnet.private_2a.id
  route_table_id = aws_route_table.private_2a.id
}

resource "aws_route_table" "private_2c" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-private-route-table-2c"
  }
}

resource "aws_route_table_association" "private_2c" {
  subnet_id      = aws_subnet.private_2c.id
  route_table_id = aws_route_table.private_2c.id
}

resource "aws_route_table" "transit_2a" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-transit-route-table-2a"
  }
}

resource "aws_route_table_association" "transit_2a" {
  subnet_id      = aws_subnet.transit_2a.id
  route_table_id = aws_route_table.transit_2a.id
}

resource "aws_route_table" "transit_2c" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-transit-route-table-2c"
  }
}

resource "aws_route_table_association" "transit_2c" {
  subnet_id      = aws_subnet.transit_2c.id
  route_table_id = aws_route_table.transit_2c.id
}
