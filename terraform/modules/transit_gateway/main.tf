resource "aws_ec2_transit_gateway" "main" {
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"

  tags = {
    Name = "transit-gateway"
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "dmz" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  vpc_id             = var.dmz_vpc_id
  subnet_ids         = var.dmz_transit_subnet_ids

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = {
    Name = "dmz-tgw-attachment"
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "internal" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  vpc_id             = var.internal_vpc_id
  subnet_ids         = var.internal_transit_subnet_ids

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = {
    Name = "internal-tgw-attachment"
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "inspection" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  vpc_id             = var.inspection_vpc_id
  subnet_ids         = var.inspection_transit_subnet_ids

  appliance_mode_support                          = "enable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = {
    Name = "inspection-tgw-attachment"
  }
}