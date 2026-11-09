output "firewall" {
  description = "Network Firewall 본체와 경로 연결에 사용할 엔드포인트 정보"
  value = {
    arn         = aws_networkfirewall_firewall.main.arn
    id          = aws_networkfirewall_firewall.main.id
    endpoint_id = local.firewall_endpoint_id
  }
}

output "rule_groups" {
  description = "4.1 담당자가 참조할 규칙 그룹 정보"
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
