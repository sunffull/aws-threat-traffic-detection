variable "project_name" {
  description = "키 별칭과 설명에 사용할 프로젝트 이름"
  type        = string
}

variable "aws_region" {
  description = "키를 생성하고 CloudWatch Logs 서비스 주체를 허용할 AWS 리전"
  type        = string
}

variable "key_rotation_period_in_days" {
  description = "고객 관리형 키 자동 교체 주기(일). AWS 허용 범위 90~2560"
  type        = number
  default     = 365

  validation {
    condition     = var.key_rotation_period_in_days >= 90 && var.key_rotation_period_in_days <= 2560
    error_message = "자동 교체 주기는 90일 이상 2560일 이하여야 합니다."
  }
}

variable "key_deletion_window_in_days" {
  description = "삭제 예약 후 실제 폐기까지 대기 기간(일). 이 기간 안에는 삭제 취소 가능"
  type        = number
  default     = 7

  validation {
    condition     = var.key_deletion_window_in_days >= 7 && var.key_deletion_window_in_days <= 30
    error_message = "삭제 대기 기간은 7일 이상 30일 이하여야 합니다."
  }
}
