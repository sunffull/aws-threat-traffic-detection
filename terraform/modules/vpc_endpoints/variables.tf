variable "project_name" {
  description = "리소스 이름에 사용할 프로젝트 이름"
  type        = string
}

variable "aws_region" {
  description = "S3 엔드포인트를 생성할 AWS 리전"
  type        = string
}

variable "vpc_id" {
  description = "S3 엔드포인트를 생성할 내부망 VPC ID"
  type        = string
}

variable "route_table_ids" {
  description = "S3 엔드포인트를 연결할 내부망 Private 라우팅 테이블 ID 목록"
  type        = list(string)
}

variable "s3_read_object_arns" {
  description = "읽도록 승인된 S3 객체 또는 경로의 ARN 목록. 비어 있으면 접근을 모두 거부"
  type        = list(string)
  default     = []
  nullable    = false

  # 버킷 전체를 뜻하는 ARN이 아니라 객체 또는 객체 경로를 받는다.
  # 버킷 이름의 와일드카드는 허용하지 않고, 객체 경로의 와일드카드는 허용한다.
  validation {
    condition = alltrue([
      for object_arn in var.s3_read_object_arns :
      can(regex("^arn:[a-z0-9-]+:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", object_arn))
    ])
    error_message = "S3 객체 ARN 또는 경로 ARN을 입력하세요. 버킷 이름에는 와일드카드를 사용할 수 없습니다."
  }
}
