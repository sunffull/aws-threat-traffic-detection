output "routing_transit_gateway_id" {
  description = "라우팅 TGW ID. attachment가 완료되어야 라우팅 테이블에 추가 가능"
  value       = aws_ec2_transit_gateway.main.id

  depends_on = [
    aws_ec2_transit_gateway_vpc_attachment.dmz,
    aws_ec2_transit_gateway_vpc_attachment.internal,
    aws_ec2_transit_gateway_vpc_attachment.inspection,
  ]
}
