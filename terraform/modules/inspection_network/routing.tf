resource "aws_route_table" "transit" {
  vpc_id = aws_vpc.inspection.id

  tags = {
    Name = "inspection-transit-route-table"
  }
}

resource "aws_route_table_association" "transit" {
  subnet_id      = aws_subnet.transit.id
  route_table_id = aws_route_table.transit.id
}

resource "aws_route_table" "firewall" {
  vpc_id = aws_vpc.inspection.id

  tags = {
    Name = "inspection-firewall-route-table"
  }
}

resource "aws_route_table_association" "firewall" {
  subnet_id      = aws_subnet.firewall.id
  route_table_id = aws_route_table.firewall.id
}

resource "aws_route" "firewall_to_transit_gateway" {
  route_table_id         = aws_route_table.firewall.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = var.transit_gateway_id
}

# 검사망의 TGW 도착 트래픽을 같은 AZ의 방화벽 엔드포인트로 보낸다.
# 방화벽 엔드포인트와 왕복 경로를 검사망 모듈 안에서 함께 관리한다.
resource "aws_route" "transit_to_firewall" {
  route_table_id         = aws_route_table.transit.id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = local.firewall_endpoint_id
}
