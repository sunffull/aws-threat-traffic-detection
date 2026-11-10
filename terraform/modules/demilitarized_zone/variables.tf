variable "aws_region" {
  description = "DMZ 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "DMZ attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "internal_vpc_cidr_block" {
  description = "DMZ에서 TGW로 전달할 내부망 목적지 CIDR"
  type        = string
}

variable "web_server_subnet_cidr_block" {
  description = "DMZ NACL에서 SSH 전달과 설치용 NAT 왕복 통신을 허용할 웹서버 서브넷 CIDR"
  type        = string
}

variable "install_mode" {
  description = "패키지 설치용 DMZ Public NACL 예외 활성화 여부"
  type        = bool
  default     = false
}

variable "vpn_client_cidr_block" {
  description = "VPN 사용자 대역 CIDR"
  type        = string
  default     = "10.8.0.0/16"
}

variable "vpn_certificate_bucket_name" {
  description = "VPN 서버 인증서를 읽을 S3 버킷 이름"
  type        = string
  nullable    = false
}

variable "vpn_certificate_prefix" {
  description = "VPN 서버 인증서가 저장될 S3 경로 접두사 (앞뒤 / 제외, 예: vpn/server)"
  type        = string
  nullable    = false
}

variable "kms_key_arn" {
  description = "EBS 루트 볼륨 암호화에 쓸 고객 관리형 키 ARN"
  type        = string
}
