output "security_alarm_topic_arn" {
  description = "누적 차단 알람을 전달하는 SNS 토픽 ARN"
  value       = aws_sns_topic.security_alarms.arn
}

output "alarm_log_groups" {
  description = "차단·탐지 알람 지표 이름별 원본 로그 그룹 이름"
  value = {
    for key in keys(local.blocked_metrics) :
    local.request_metrics[key].name => var.log_groups[local.request_metrics[key].log_group].name
  }
}
