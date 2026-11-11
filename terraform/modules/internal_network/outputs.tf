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

output "web_acl" {
  description = "내부 ALB를 보호하는 WAF Web ACL의 이름과 ARN"
  value = {
    name = aws_wafv2_web_acl.web_acl.name
    arn  = aws_wafv2_web_acl.web_acl.arn
  }
}
