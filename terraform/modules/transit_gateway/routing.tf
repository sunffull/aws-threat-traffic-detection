resource "aws_ec2_transit_gateway_route_table" "pre_inspection" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id

  tags = {
    Name = "pre-inspection-tgw-route-table"
  }
}

resource "aws_ec2_transit_gateway_route_table" "post_inspection" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id

  tags = {
    Name = "post-inspection-tgw-route-table"
  }
}

resource "aws_ec2_transit_gateway_route_table_association" "dmz" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dmz.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.pre_inspection.id
}

resource "aws_ec2_transit_gateway_route_table_association" "internal" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.internal.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.pre_inspection.id
}

resource "aws_ec2_transit_gateway_route_table_association" "inspection" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.post_inspection.id
}

# 검사 전 테이블 경로 - 모든 트래픽을 검사망으로 보낸다.
resource "aws_ec2_transit_gateway_route" "pre_inspection_default" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.pre_inspection.id
}

# 검사 후 테이블 경로
# dmz, internal - vpc cidr 경로 등록 (전파)
# 10.8.0.0/16 - vpn 대역은 dmz 대상으로 정적 경로 등록
# 0.0.0.0/0 - 위 대역 외의 목적지는 dmz로 전달
resource "aws_ec2_transit_gateway_route_table_propagation" "post_inspection_to_dmz" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dmz.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.post_inspection.id
}

resource "aws_ec2_transit_gateway_route_table_propagation" "post_inspection_to_internal" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.internal.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.post_inspection.id
}

resource "aws_ec2_transit_gateway_route" "post_inspection_to_vpn" {
  # TODO(3.1): VPN 생성 시 CIDR 출력값을 주입받도록 리팩토링한다.
  destination_cidr_block         = "10.8.0.0/16"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dmz.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.post_inspection.id
}

resource "aws_ec2_transit_gateway_route" "post_inspection_default" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.dmz.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.post_inspection.id
}
