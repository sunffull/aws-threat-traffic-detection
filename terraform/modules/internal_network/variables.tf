variable "project_name" {
  description = "내부망 리소스 이름에 사용할 프로젝트 식별자"
  type        = string
}

variable "s3_read_object_arns" {
  description = "S3 엔드포인트에서 GetObject를 허용할 객체 ARN 목록. 빈 목록은 전체 거부"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for object_arn in var.s3_read_object_arns :
      can(regex("^arn:[a-z0-9-]+:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/.+$", object_arn))
    ])
    error_message = "버킷 이름에 와일드카드가 없는 S3 객체 또는 객체 경로 ARN을 지정해야 합니다."
  }
}

variable "aws_region" {
  description = "내부망 서브넷의 가용 영역을 구성할 AWS 리전"
  type        = string
}

variable "transit_gateway_id" {
  description = "내부망 attachment 생성이 완료된 TGW ID"
  type        = string
}

variable "vpn_client_cidr_block" {
  description = "내부망에서 TGW로 반환할 VPN 사용자 대역 CIDR"
  type        = string
}

variable "kms_key_arn" {
  description = "EBS 루트 볼륨 암호화에 쓸 고객 관리형 키 ARN"
  type        = string
}

variable "web_server_ssh_public_key" {
  description = "웹서버 관리용 SSH 공개키(OpenSSH 형식). 개인키는 저장소와 state에 두지 않음"
  type        = string
}

variable "install_mode" {
  description = "패키지 설치용 내부망 인터넷 경로 활성화 여부"
  type        = bool
  default     = false
}

variable "web_server_ami_id" {
  description = "웹서버 골든 AMI ID. 비우면 Ubuntu 공식 AMI를 쓴다"
  type        = string
  default     = ""
}

variable "scenario7_route" {
  description = "시나리오 7용 내부망 인터넷 경로 활성화 여부"
  type        = bool
  default     = false
}

variable "waf_log_group_arn" {
  description = "WAF 로그를 보낼 CloudWatch 로그 그룹 ARN. 로그 그룹 이름은 aws-waf-logs-로 시작해야 함"
  type        = string
}

variable "waf_login_rate_limit" {
  description = "같은 IP의 로그인 시도 속도 제한. 경로가 uri_path로 끝나는 POST 요청만 셈"
  type = object({
    limit                 = optional(number, 10)
    evaluation_window_sec = optional(number, 60)
    uri_path              = optional(string, "/login.php")
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.waf_login_rate_limit.limit >= 10
    error_message = "속도 기반 룰 한도는 10 이상이어야 합니다."
  }

  validation {
    condition     = contains([60, 120, 300, 600], var.waf_login_rate_limit.evaluation_window_sec)
    error_message = "평가 창은 60, 120, 300, 600초 중 하나여야 합니다."
  }
}

variable "enable_web_acl_association" {
  description = "Web ACL을 내부 ALB에 연결할지 여부. 기본은 연결, 시나리오3 적용 전(Before) 화면 확보 때만 false"
  type        = bool
  default     = true
}

variable "waf_rule_action_mode" {
  description = "Core rule set·SQL database·로그인 속도 제한 룰의 처리 방식. COUNT는 차단하지 않고 로그에만 남기는 시험 모드, BLOCK은 차단. Known bad inputs는 항상 차단"
  type        = string
  default     = "BLOCK"

  validation {
    condition     = contains(["COUNT", "BLOCK"], var.waf_rule_action_mode)
    error_message = "waf_rule_action_mode는 COUNT 또는 BLOCK이어야 합니다."
  }
}

variable "waf_false_positive_rule_overrides" {
  description = "오탐으로 확인되어 Count로 바꿀 관리형 하위 룰 이름 목록. 이름이 틀리면 AWS WAF가 오류 없이 무시함"
  type = object({
    common_rule_set = optional(list(string), [])
    sql_database    = optional(list(string), [])
  })
  default  = {}
  nullable = false
}

variable "waf_managed_rule_group_versions" {
  description = "관리형 룰 그룹의 고정 버전. AWS 기본 버전이 바뀌어도 시험 결과가 달라지지 않도록 고정"
  type = object({
    common_rule_set  = string
    sql_database     = string
    known_bad_inputs = string
  })
  default = {
    common_rule_set  = "Version_1.23"
    sql_database     = "Version_2.5"
    known_bad_inputs = "Version_1.26"
  }
}
