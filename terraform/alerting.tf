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

module "alerting" {
  source = "./modules/alerting"

  enable_security_notifications          = var.enable_security_notifications
  slack_webhook_parameter_name           = var.slack_webhook_parameter_name
  enable_notification_alarm_subscription = var.enable_notification_alarm_subscription
  project_name                           = var.project_name
  aws_region                             = var.aws_region
  kms_key_arn                            = aws_kms_key.customer_managed.arn
  security_alarm_topic_arn               = module.security_monitoring.security_alarm_topic_arn
  blocked_log_patterns                   = module.security_monitoring.blocked_log_patterns
  log_groups                             = module.logging.log_groups
}

output "security_notification_lambda_arn" {
  value = var.enable_security_notifications ? module.alerting.lambda_arn : null
}
