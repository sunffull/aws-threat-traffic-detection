variable "project_name" {
  description = "리소스 이름과 태그에 붙는 프로젝트 이름"
  type        = string
  default     = "cnb"
}

variable "aws_region" {
  description = "리소스를 만들 리전. backend.tf의 region과 같아야 한다"
  type        = string
  default     = "ap-northeast-2"
}

variable "install_mode" {
  description = "패키지 설치용 내부망 인터넷 경로 활성화 여부."
  type        = bool
  default     = false
}

variable "scenario7_route" {
  description = "시나리오 7용 내부망 인터넷 경로만 활성화 여부."
  type        = bool
  default     = false
}

variable "enable_guardduty" {
  description = "GuardDuty 활성화 여부"
  type        = bool
  default     = false
}

variable "enable_access_analyzer" {
  description = "외부 접근 분석기 생성 여부"
  type        = bool
  default     = false
}

variable "enable_securityhub" {
  description = "Security Hub CSPM 활성화 여부"
  type        = bool
  default     = false
}

variable "logging_monitoring" {
  description = "시나리오별 차단 규칙과 CloudWatch 알람 설정"
  type = object({
    waf_rule_ids = optional(map(string), {})
    network_firewall_signature_ids = optional(map(number), {
      scenario1 = 1000101
      scenario7 = 1000201
    })
    blocked_events_threshold = optional(number, 5)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logging_monitoring.blocked_events_threshold > 0
    error_message = "차단 알람 임계값은 0보다 커야 합니다."
  }
}

variable "s3_read_object_arns" {
  description = "내부망 S3 엔드포인트의 GetObject 허용 대상 ARN 목록"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "enable_firewall_detection_rules" {
  description = "검사망 Network Firewall 탐지·차단 그룹의 정책 연결 여부"
  type        = bool
  default     = false
}

variable "enable_security_notifications" {
  description = "WBS 4.3 Slack 알림 Lambda 생성 여부"
  type        = bool
  default     = false
}

variable "slack_webhook_parameter_name" {
  description = "Slack 웹훅을 저장한 SSM SecureString 파라미터 이름"
  type        = string
  default     = "/cnb/slack-webhook-url"
}

variable "enable_notification_alarm_subscription" {
  description = "3.2 차단 알람 SNS를 Lambda에 연결할지 여부"
  type        = bool
  default     = false
}
