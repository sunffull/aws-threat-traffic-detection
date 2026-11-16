output "security_alarm_topic_arn" {
  description = "누적 차단 알람을 전달하는 SNS 토픽 ARN"
  value       = aws_sns_topic.security_alarms.arn
}
