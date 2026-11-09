variable "project_name" {
  description = "Web ACL 이름에 사용할 프로젝트 이름"
  type        = string
}

# 리소스 생성 전에도 연결 여부를 판정할 수 있도록 ARN을 담은 객체의 유무로 분기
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
