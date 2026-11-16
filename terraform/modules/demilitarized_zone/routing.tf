resource "aws_route_table" "public" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-public-route-table"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route" "public_to_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.dmz.id
}

resource "aws_route" "public_to_internal" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = var.internal_vpc_cidr_block
  transit_gateway_id     = var.transit_gateway_id
}

resource "aws_route_table" "transit" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-transit-route-table"
  }
}

resource "aws_route_table_association" "transit" {
  subnet_id      = aws_subnet.transit.id
  route_table_id = aws_route_table.transit.id
}

resource "aws_route" "transit_to_nat_gateway" {
  route_table_id         = aws_route_table.transit.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.dmz.id
}

resource "aws_route" "transit_to_vpn_server" {
  route_table_id         = aws_route_table.transit.id
  destination_cidr_block = var.vpn_client_cidr_block
  network_interface_id   = aws_instance.vpn_server.primary_network_interface_id
}
