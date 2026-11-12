variable "project_name" {
  description = "리소스 이름에 사용할 프로젝트 이름"
  type        = string
  nullable    = false
}

variable "aws_region" {
  description = "서비스를 구성할 AWS 리전"
  type        = string
  nullable    = false
}

variable "enable_guardduty" {
  description = "enable_guardduty 활성화 여부"
  type        = bool
  nullable    = false
  default     = false
}

variable "enable_access_analyzer" {
  description = "enable_access_analyzer 활성화 여부"
  type        = bool
  nullable    = false
  default     = false
}

variable "enable_securityhub" {
  description = "enable_securityhub 활성화 여부"
  type        = bool
  nullable    = false
  default     = false
}


variable "notification_lambda_arn" {
  description = "4.3 알림용 Lambda의 별칭 없는 함수 ARN"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_guardduty || can(regex("^arn:[^:]+:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+$", var.notification_lambda_arn))
    error_message = "GuardDuty 활성화 시 알림용 Lambda의 별칭 없는 함수 ARN을 입력하세요."
  }
}

variable "config_log_bucket_name" {
  description = "기존 Config 저장 버킷 이름. s3:// 접두사 없이 입력"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_securityhub || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.config_log_bucket_name))
    error_message = "CSPM과 Config 활성화 시 기존 로그 버킷 이름이 필요합니다."
  }
}

variable "config_log_prefix" {
  description = "Config 전용 저장 경로"
  type        = string
  nullable    = false
  default     = "config"
  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9/_-]*$", var.config_log_prefix))
    error_message = "Config 저장 경로는 비어 있지 않은 전용 접두사를 사용하세요."
  }
}

variable "config_log_kms_key_arn" {
  description = "Config 저장용 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_securityhub || can(regex("^arn:[^:]+:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.config_log_kms_key_arn))
    error_message = "CSPM과 Config 활성화 시 고객 관리형 KMS 키 ARN이 필요합니다."
  }
}





