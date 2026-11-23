output "security_alarm_topic_arn" {
  description = "누적 차단 알람을 전달하는 SNS 토픽 ARN"
  value       = aws_sns_topic.security_alarms.arn
}

output "blocked_log_patterns" {
  description = "알림 Lambda에 전달할 로그 필터"
  value = {
    network_firewall_alert   = "{ (${local.network_firewall_block_condition}) || ($.event.alert.signature_id = 1000101) }"
    web_application_firewall = "{ ${local.waf_block_condition} }"
  }
}
