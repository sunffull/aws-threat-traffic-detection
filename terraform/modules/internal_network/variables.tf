variable "transit_gateway_id" {
  description = "내부망 attachment 생성이 완료된 TGW ID"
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
