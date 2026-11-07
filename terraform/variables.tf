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

variable "network_firewall" {
  description = "로그를 연결할 Network Firewall. 미지정 시 연결 생략"
  type        = object({ arn = string })
  default     = null
}

variable "waf_web_acl" {
  description = "로그를 연결할 동일 계정·리전의 Regional WAF Web ACL. 미지정 시 연결 생략"
  type        = object({ arn = string })
  default     = null
}
