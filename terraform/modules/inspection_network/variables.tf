variable "aws_region" {
  description = "검사망 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "검사망 attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "project_name" {
  description = "검사망 리소스 이름에 사용할 프로젝트 식별자"
  type        = string
}

variable "kms_key_arn" {
  description = "루트에서 관리하는 대칭형 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:[a-z0-9-]+:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.kms_key_arn))
    error_message = "기존 고객 관리형 KMS 키의 key ARN을 입력하세요."
  }
}

variable "install_mode" {
  description = "웹서버 패키지 설치를 위한 인터넷 HTTP·HTTPS 통행 허용 여부"
  type        = bool
  default     = false
}

variable "enable_detection_rules" {
  description = "탐지·차단 규칙 그룹의 방화벽 정책 연결 여부"
  type        = bool
  default     = false
}

variable "vpn_client_cidr_block" {
  description = "VPN 클라이언트 IPv4 CIDR. 첫 번째 /24는 관리, 두 번째 /24는 보안 시험용"
  type        = string
}

variable "internal_vpc_cidr_block" {
  description = "내부망 모듈이 관리하는 VPC CIDR"
  type        = string
}

variable "web_server_subnet_cidr_block" {
  description = "내부망 모듈이 관리하는 웹서버 서브넷 CIDR"
  type        = string
}

variable "dmz_vpc_cidr_block" {
  description = "HOME_NET에 포함하고 인터넷 목적지에서 제외할 DMZ CIDR"
  type        = string
  default     = "10.0.0.0/16"
}
