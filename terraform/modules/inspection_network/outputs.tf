output "vpc_id" {
  description = "검사망 VPC ID"
  value       = aws_vpc.inspection.id
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 검사망 서브넷 ID"
  value       = [aws_subnet.transit.id]
}

# 방화벽 모듈이 기존 검사망의 리소스를 재사용하도록 전달한다.
output "firewall_subnet_id" {
  description = "Network Firewall 전용 서브넷 ID"
  value       = aws_subnet.firewall.id
}

output "firewall_availability_zone" {
  description = "Network Firewall 전용 서브넷의 가용 영역"
  value       = aws_subnet.firewall.availability_zone
}

output "transit_route_table_id" {
  description = "Network Firewall 방향 기본 경로를 추가할 TGW 라우팅 테이블 ID"
  value       = aws_route_table.transit.id
}
