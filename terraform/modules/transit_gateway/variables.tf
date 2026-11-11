variable "dmz_vpc_id" {
  description = "TGW 연결 DMZ VPC ID"
  type        = string
}

variable "dmz_transit_subnet_ids" {
  description = "TGW 연결 DMZ 서브넷 ID 목록"
  type        = list(string)
}

variable "internal_vpc_id" {
  description = "TGW 연결 내부망 VPC ID"
  type        = string
}

variable "internal_transit_subnet_ids" {
  description = "TGW 연결 내부망 서브넷 ID 목록"
  type        = list(string)
}

variable "inspection_vpc_id" {
  description = "TGW 연결 검사망 VPC ID"
  type        = string
}

variable "inspection_transit_subnet_ids" {
  description = "TGW 연결 검사망 서브넷 ID 목록"
  type        = list(string)
}

variable "vpn_client_cidr_block" {
  description = "검사 후 DMZ로 반환할 VPN 사용자 대역 CIDR"
  type        = string
}
