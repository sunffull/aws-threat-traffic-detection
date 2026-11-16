variable "aws_region" {
  description = "검사망 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "검사망 attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "project_name" {
  description = "검사망 방화벽 리소스 이름과 태그에 사용할 프로젝트 이름"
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
  description = "탐지·차단 그룹을 정책에 연결할지 여부. 기본 통행과 기본 거부는 유지"
  type        = bool
  default     = false
}

variable "log_groups" {
  description = "logging 모듈에서 생성한 Network Firewall ALERT·FLOW 로그 그룹 이름"
  type = object({
    alert_name = string
    flow_name  = string
  })
  nullable = false

  validation {
    condition = (
      length(trimspace(var.log_groups.alert_name)) > 0 &&
      length(trimspace(var.log_groups.flow_name)) > 0
    )
    error_message = "ALERT·FLOW 로그 그룹 이름을 모두 전달하세요. ARN 대신 이름을 사용합니다."
  }
}

variable "vpn_client_cidr_block" {
  description = "DMZ 모듈이 관리하는 VPN 사용자 /16 대역. 첫 /24는 관리, 다음 /24는 공격 실습"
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
