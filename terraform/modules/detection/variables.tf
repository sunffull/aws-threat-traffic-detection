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

variable "enable_macie" {
  description = "enable_macie 활성화 여부"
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

variable "enable_macie_job" {
  description = "합성 데이터 1회 검사 작업 생성 여부. 파일 업로드 후에만 true"
  type        = bool
  nullable    = false
  default     = false
  validation {
    condition     = !var.enable_macie_job || var.enable_macie
    error_message = "Macie 작업을 생성하려면 enable_macie도 true여야 합니다."
  }
}

variable "macie_source_bucket_name" {
  description = "합성 고객 파일이 있는 같은 계정·리전의 버킷"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_macie_job || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.macie_source_bucket_name))
    error_message = "Macie 작업에는 합성 데이터가 있는 기존 버킷 이름이 필요합니다."
  }
}

variable "macie_source_prefix" {
  description = "검사할 객체 키 접두사. 슬래시로 끝나는 전용 경로"
  type        = string
  nullable    = false
  default     = "synthetic/"
  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9/_-]*/$", var.macie_source_prefix))
    error_message = "계정 전체 검사를 피하도록 synthetic/ 같은 비어 있지 않은 전용 경로를 입력하세요."
  }
}

variable "macie_results_bucket_name" {
  description = "Macie 검사 결과 저장용 기존 버킷"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_macie_job || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.macie_results_bucket_name))
    error_message = "Macie 작업에는 검사 결과 저장 버킷이 필요합니다."
  }
}

variable "macie_results_kms_key_arn" {
  description = "Macie 결과 암호화용 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false
  default     = ""
  validation {
    condition     = !var.enable_macie_job || can(regex("^arn:[^:]+:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.macie_results_kms_key_arn))
    error_message = "Macie 작업에는 결과 암호화용 고객 관리형 KMS 키 ARN이 필요합니다."
  }
}
