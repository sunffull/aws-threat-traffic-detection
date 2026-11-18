output "vpc_id" {
  description = "검사망 VPC ID"
  value       = aws_vpc.inspection.id
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 검사망 서브넷 ID"
  value       = [aws_subnet.transit.id]
}

output "firewall" {
  description = "검사망 Network Firewall과 엔드포인트 정보"
  value = {
    arn         = aws_networkfirewall_firewall.main.arn
    id          = aws_networkfirewall_firewall.main.id
    endpoint_id = local.firewall_endpoint_id
  }
}

output "rule_groups" {
  description = "Network Firewall 규칙 그룹 ARN 및 예약 용량"
  value = {
    base = {
      arn      = aws_networkfirewall_rule_group.base.arn
      capacity = aws_networkfirewall_rule_group.base.capacity
    }
    detection = {
      arn      = aws_networkfirewall_rule_group.detection.arn
      capacity = aws_networkfirewall_rule_group.detection.capacity
    }
  }
}
