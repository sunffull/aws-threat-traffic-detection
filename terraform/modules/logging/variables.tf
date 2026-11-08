variable "project_name" {
  description = "로그 리소스 이름에 사용할 프로젝트 이름"
  type        = string
}

variable "aws_region" {
  description = "로그 리소스를 생성할 AWS 리전"
  type        = string
}

variable "vpc_ids" {
  description = "Flow Logs를 활성화할 VPC의 이름별 ID"
  type        = map(string)
}

variable "monitoring" {
  description = "시나리오별 차단 규칙과 CloudWatch 알람 설정"
  type = object({
    waf_rule_ids                   = optional(map(string), {})
    network_firewall_signature_ids = optional(map(number), {})
    blocked_events_threshold       = optional(number, 5)
  })
  default  = {}
  nullable = false
}
