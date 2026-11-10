variable "aws_region" {
  description = "내부망 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "내부망 attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "vpn_client_cidr_block" {
  description = "내부망에서 TGW로 반환할 VPN 사용자 대역 CIDR"
  type        = string
}

variable "kms_key_arn" {
  description = "EBS 루트 볼륨 암호화에 쓸 고객 관리형 키 ARN"
  type        = string
}

variable "install_mode" {
  description = "패키지 설치용 내부망 인터넷 경로 활성화 여부"
  type        = bool
  default     = false
}

variable "scenario7_route" {
  description = "시나리오 7용 내부망 인터넷 경로 활성화 여부"
  type        = bool
  default     = false
}
