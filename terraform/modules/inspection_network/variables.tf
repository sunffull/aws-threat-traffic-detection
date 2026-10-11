variable "aws_region" {
  description = "검사망 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "검사망 attachment 생성이 완료된 TGW ID"
  type        = string
}
