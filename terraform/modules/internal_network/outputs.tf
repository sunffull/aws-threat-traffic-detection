output "vpc_id" {
  description = "내부망 VPC ID"
  value       = aws_vpc.internal.id
}

output "vpc_cidr_block" {
  description = "내부망 VPC CIDR"
  value       = aws_vpc.internal.cidr_block
}

output "web_server_subnet_cidr_block" {
  description = "웹서버가 배치된 내부망 2a 서브넷 CIDR"
  value       = aws_subnet.private_2a.cidr_block
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 내부망 서브넷 ID"

  value = [
    aws_subnet.transit_2a.id,
    aws_subnet.transit_2c.id,
  ]
}

output "web_server_alb_dns_name" {
  description = "웹 서버 ALB의 DNS"
  value       = aws_lb.web_server_alb.dns_name
}

# 엔드포인트 모듈이 기존 Private 라우팅 테이블을 재사용하도록 ID를 전달한다.
output "private_route_table_ids" {
  description = "S3 엔드포인트를 연결할 내부망 Private 라우팅 테이블 ID"

  value = [
    aws_route_table.private_2a.id,
    aws_route_table.private_2c.id,
  ]
}
