variable "project_name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "kms_key_arn" {
  type = string
}

variable "security_alarm_topic_arn" {
  type = string
}

variable "blocked_log_patterns" {
  type = map(string)
}

variable "log_groups" {
  type = map(object({ name = string, arn = string }))
}

variable "enable_security_notifications" {
  description = "WBS 4.3 Slack 알림 Lambda 생성 여부"
  type        = bool
  default     = false
}

variable "slack_webhook_parameter_name" {
  description = "Slack 웹훅을 저장한 SSM SecureString 파라미터 이름"
  type        = string
  default     = ""
}

variable "enable_notification_alarm_subscription" {
  description = "3.2 차단 알람 SNS를 Lambda에 연결할지 여부"
  type        = bool
  default     = false
}
