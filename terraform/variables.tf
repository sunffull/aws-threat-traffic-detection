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

# 승인 객체는 데이터 담당 작업과 연결한다.
# 아직 지정되지 않았다면 엔드포인트 정책이 S3 접근을 모두 거부한다.
variable "s3_read_object_arns" {
  description = "내부망에서 읽도록 승인된 S3 객체 또는 경로의 ARN 목록"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "enable_firewall_detection_rules" {
  description = "검사망 Network Firewall 탐지·차단 그룹의 정책 연결 여부"
  type        = bool
  default     = false
}
