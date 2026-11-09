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

variable "enable_firewall_detection_rules" {
  description = "네트워크 방화벽 탐지·차단 그룹의 정책 연결 여부"
  type        = bool
  default     = false
}

variable "network_firewall_kms_key_arn" {
  description = "Network Firewall에 사용할 기존 고객 관리형 KMS 키 ARN. PR #11 통합 후 모듈 출력으로 연결"
  type        = string
  nullable    = false
}
