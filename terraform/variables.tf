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

variable "enable_web_acl_association" {
  description = "Web ACL을 내부 ALB에 연결할지 여부. 기본은 연결, 시나리오3 적용 전(Before) 화면 확보 때만 false"
  type        = bool
  default     = true
}

variable "waf_rule_action_mode" {
  description = "Core rule set·SQL database·로그인 속도 제한 룰의 처리 방식. COUNT로 정상 요청 오탐을 먼저 보고 BLOCK으로 전환. Known bad inputs는 항상 차단"
  type        = string
  default     = "BLOCK"
}

variable "waf_false_positive_rule_overrides" {
  description = "오탐으로 확인되어 Count로 바꿀 관리형 하위 룰 이름 목록. 예행 결과는 PR로 기본값에 반영"
  type = object({
    common_rule_set = optional(list(string), [])
    sql_database    = optional(list(string), [])
  })
  default  = {}
  nullable = false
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
  default = {
    waf_rule_ids = {
      common_rule_set  = "AWSManagedRulesCommonRuleSet"
      sql_database     = "AWSManagedRulesSQLiRuleSet"
      known_bad_inputs = "AWSManagedRulesKnownBadInputsRuleSet"
      login_rate_limit = "login-rate-limit"
    }
  }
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
