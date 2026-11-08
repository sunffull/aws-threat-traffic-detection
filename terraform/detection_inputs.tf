variable "config_log_bucket_name" {
  description = "기존 Config 저장 버킷 이름. s3:// 접두사 없이 입력"
  type        = string
  nullable    = false
  default     = ""
}

variable "config_log_prefix" {
  description = "Config 전용 저장 경로"
  type        = string
  nullable    = false
  default     = "config"
}

variable "config_log_kms_key_arn" {
  description = "Config 저장용 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false
  default     = ""
}

variable "enable_macie_job" {
  description = "합성 데이터 1회 검사 작업 생성 여부. 파일 업로드 후에만 true"
  type        = bool
  nullable    = false
  default     = false
}

variable "macie_source_bucket_name" {
  description = "합성 고객 파일이 있는 같은 계정·리전의 버킷"
  type        = string
  nullable    = false
  default     = ""
}

variable "macie_source_prefix" {
  description = "검사할 객체 키 접두사. 슬래시로 끝나는 전용 경로"
  type        = string
  nullable    = false
  default     = "synthetic/"
}

variable "macie_results_bucket_name" {
  description = "Macie 검사 결과 저장용 기존 버킷"
  type        = string
  nullable    = false
  default     = ""
}

variable "macie_results_kms_key_arn" {
  description = "Macie 결과 암호화용 고객 관리형 KMS 키 ARN"
  type        = string
  nullable    = false
  default     = ""
}
