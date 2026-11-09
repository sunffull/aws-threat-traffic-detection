variable "project_name" {
  description = "리소스 이름과 태그에 사용할 프로젝트 이름"
  type        = string
}

variable "vpc_id" {
  description = "방화벽을 배치할 검사망 VPC ID"
  type        = string
}

variable "firewall_subnet_id" {
  description = "방화벽 전용 서브넷 ID"
  type        = string
}

variable "firewall_availability_zone" {
  description = "방화벽 전용 서브넷의 가용 영역"
  type        = string
}

variable "transit_route_table_id" {
  description = "방화벽 방향 기본 경로를 추가할 검사망 TGW 라우팅 테이블 ID"
  type        = string
}

variable "install_mode" {
  description = "웹서버의 패키지 설치용 HTTP·HTTPS 통행 허용 여부"
  type        = bool
  default     = false
}

variable "enable_detection_rules" {
  description = "탐지·차단 그룹을 방화벽 정책에 연결할지 여부. 기본 통행과 기본 거부 정책은 유지"
  type        = bool
  default     = false
}

variable "log_groups" {
  description = "3.2에서 만든 ALERT·FLOW 로그 그룹 이름. 미연결 상태에서는 로깅 리소스를 생성하지 않음"
  type = object({
    alert_name = string
    flow_name  = string
  })
  default = null

  validation {
    condition = var.log_groups == null ? true : (
      length(trimspace(var.log_groups.alert_name)) > 0 &&
      length(trimspace(var.log_groups.flow_name)) > 0
    )
    error_message = "ALERT와 FLOW 로그 그룹 이름을 모두 입력하세요. ARN이 아닌 이름을 전달합니다."
  }
}

# PR #13이 main에 반영되면 기존 네트워크 모듈의 출력을 연결한다.
# 현재 기본값은 프로젝트 네트워크 정책표의 주소 대역이다.
variable "vpn_client_cidr_block" {
  description = "VPN 사용자 주소 대역. 관리용 주소는 이 /16의 첫 번째 /24를 사용"
  type        = string
  default     = "10.8.0.0/16"
}

variable "internal_vpc_cidr_block" {
  description = "내부망 주소 대역"
  type        = string
}

variable "web_server_subnet_cidr_block" {
  description = "관리 SSH와 설치 통행을 허용할 웹서버 서브넷 대역"
  type        = string
  default     = "10.1.1.0/24"
}

variable "dmz_vpc_cidr_block" {
  description = "HOME_NET에 포함하고 인터넷 목적지에서 제외할 DMZ 대역"
  type        = string
  default     = "10.0.0.0/16"
}

variable "inspection_vpc_cidr_block" {
  description = "인터넷 목적지에서 제외할 검사망 대역"
  type        = string
  default     = "10.2.0.0/16"
}

variable "kms_key_arn" {
  description = "Network Firewall 암호화에 사용할 기존 대칭형 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false

  validation {
    condition = can(regex(
      "^arn:[a-z0-9-]+:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$",
      var.kms_key_arn
    ))
    error_message = "기존 고객 관리형 KMS 키의 key ARN을 입력하세요."
  }
}
