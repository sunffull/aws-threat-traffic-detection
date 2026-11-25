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

variable "web_server_ami_id" {
  description = "웹서버 골든 AMI ID. 비우면 Ubuntu 공식 AMI로 띄운다"
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.web_server_ami_id == "" || can(regex("^ami-[0-9a-f]{8,17}$", var.web_server_ami_id))
    error_message = "web_server_ami_id는 비우거나 ami-로 시작하는 ID여야 합니다."
  }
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
