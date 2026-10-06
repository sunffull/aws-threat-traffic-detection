output "vpc_id" {
  description = "검사망 VPC ID"
  value       = aws_vpc.inspection.id
}

output "transit_gateway_subnet_ids" {
  description = "TGW 연동을 위한 검사망 서브넷 ID"
  value       = [aws_subnet.transit.id]
}
