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

variable "network_firewall" {
  description = "로그를 연결할 Network Firewall. 미지정 시 연결 생략"
  type        = object({ arn = string })
  default     = null
}

variable "waf_web_acl" {
  description = "로그를 연결할 Regional WAF Web ACL. 미지정 시 연결 생략"
  type        = object({ arn = string })
  default     = null
}
