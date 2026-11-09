variable "project_name" {
  description = "Web ACL 이름에 사용할 프로젝트 이름"
  type        = string
}

variable "load_balancer" {
  description = "Web ACL을 연결할 내부 ALB(WBS 3.1). 미지정 시 연결 생략"
  type        = object({ arn = string })
  default     = null
}

variable "log_group" {
  description = "WAF 로그를 보낼 CloudWatch 로그 그룹(WBS 3.2). 이름이 aws-waf-logs-로 시작해야 함. 미지정 시 로깅 생략"
  type        = object({ arn = string })
  default     = null
}

variable "login_rate_limit" {
  description = "같은 IP의 로그인 시도 속도 제한. 경로가 uri_path로 끝나는 POST 요청만 셈"
  type = object({
    limit                 = optional(number, 10)
    evaluation_window_sec = optional(number, 60)
    uri_path              = optional(string, "/login.php")
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.login_rate_limit.limit >= 10
    error_message = "속도 기반 룰 한도는 10 이상이어야 합니다."
  }

  validation {
    condition     = contains([60, 120, 300, 600], var.login_rate_limit.evaluation_window_sec)
    error_message = "평가 창은 60, 120, 300, 600초 중 하나여야 합니다."
  }
}

variable "rule_action_mode" {
  description = "Core rule set·SQL database·로그인 속도 제한 룰의 처리 방식. COUNT는 차단하지 않고 로그에만 남기는 시험 모드, BLOCK은 차단. Known bad inputs는 항상 차단"
  type        = string
  default     = "BLOCK"

  validation {
    condition     = contains(["COUNT", "BLOCK"], var.rule_action_mode)
    error_message = "rule_action_mode는 COUNT 또는 BLOCK이어야 합니다."
  }
}

variable "managed_rule_group_versions" {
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
