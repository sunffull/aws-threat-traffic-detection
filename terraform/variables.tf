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

variable "notification_lambda_arn" {
  description = "알림용 Lambda 함수 ARN"
  type        = string
  default     = ""
  nullable    = false
}

variable "enable_macie" {
  description = "Macie 활성화 여부"
  type        = bool
  default     = false
}

variable "logging_monitoring" {
  description = "시나리오별 차단 규칙과 CloudWatch 알람 설정"
  type = object({
    waf_rule_ids                   = optional(map(string), {})
    network_firewall_signature_ids = optional(map(number), {})
    blocked_events_threshold       = optional(number, 5)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logging_monitoring.blocked_events_threshold > 0
    error_message = "차단 알람 임계값은 0보다 커야 합니다."
  }
}
