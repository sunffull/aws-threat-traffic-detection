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

resource "aws_route" "internal_to_vpn" {
  for_each = {
    private_2a = aws_route_table.private_2a.id
    private_2c = aws_route_table.private_2c.id
  }

  route_table_id         = each.value
  # TODO(3.1): VPN 생성 시 CIDR 출력값을 주입받도록 리팩토링한다.
  destination_cidr_block = "10.8.0.0/16"
  transit_gateway_id     = var.transit_gateway_id
}

# 설치 모드 또는 시나리오 7이 활성화된 경우에만 인터넷 기본 경로를 만든다.
resource "aws_route" "internal_to_internet" {
  for_each = (var.install_mode || var.scenario7_route) ? {
    private_2a = aws_route_table.private_2a.id
    private_2c = aws_route_table.private_2c.id
  } : {}

  route_table_id         = each.value
  destination_cidr_block = "0.0.0.0/0"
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
