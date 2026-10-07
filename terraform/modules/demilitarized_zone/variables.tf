variable "transit_gateway_id" {
  description = "DMZ attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "internal_vpc_cidr_block" {
  description = "DMZ에서 TGW로 전달할 내부망 목적지 CIDR"
  type        = string
}
