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

variable "vpn_client_cidr_block" {
  description = "VPN 사용자 대역 CIDR"
  type        = string
  default     = "10.8.0.0/16"
}
