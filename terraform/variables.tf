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

variable "install_mode" {
  description = "웹서버 패키지 설치용 인터넷 경로(내부망 RT 경로, 웹서버 SG 아웃바운드, NFW 설치 허용 룰)를 여는지 여부"
  type        = bool
  default     = false
}

variable "scenario7_route" {
  description = "시나리오7 검증용으로 내부망 인터넷 방향 경로만 여는지 여부(SG·NFW 허용은 열지 않음)"
  type        = bool
  default     = false
}

variable "enable_managed_threat_detection" {
  description = "GuardDuty, Security Hub, IAM Access Analyzer, Macie, AWS Config를 켜는지 여부. 시연 당일에만 true"
  type        = bool
  default     = false
}
