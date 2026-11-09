variable "project_name" {
  description = "리소스 이름과 태그에 붙는 프로젝트 이름"
  type        = string
  default     = "cnb"
}

variable "aws_region" {
  description = "리소스를 만들 리전. backend.tf의 region과 같아야 한다"
  type        = string
  default     = "ap-northeast-2"
}

variable "kms_key_administrator_arns" {
  description = "고객 관리형 키의 관리자 IAM ARN 목록. 계정 ID가 들어가므로 terraform.tfvars(커밋 제외)로 지정"
  type        = list(string)
  default     = []
}

variable "kms_key_user_arns" {
  description = "고객 관리형 키의 사용자 IAM ARN 목록. 계정 ID가 들어가므로 terraform.tfvars(커밋 제외)로 지정"
  type        = list(string)
  default     = []
}
