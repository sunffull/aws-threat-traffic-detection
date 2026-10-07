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

# 추후 패키지 설치시에만 0.0.0.0/0 대역에서 tgw로 가는 경로를 임시로 추가한다. 
resource "aws_route" "internal_to_vpn" {
  for_each = {
    private_2a = aws_route_table.private_2a.id
    private_2c = aws_route_table.private_2c.id
  }

  route_table_id         = each.value
  destination_cidr_block = "10.8.0.0/16"
  transit_gateway_id     = var.transit_gateway_id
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
