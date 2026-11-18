output "vpc_id" {
  description = "검사망 VPC ID"
  value       = aws_vpc.inspection.id
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 검사망 서브넷 ID"
  value       = [aws_subnet.transit.id]
}

output "network_firewall_arn" {
  description = "검사망 Network Firewall ARN"
  value       = aws_networkfirewall_firewall.main.arn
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
