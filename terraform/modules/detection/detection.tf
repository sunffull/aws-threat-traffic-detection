# 활성화 여부: 시연 전까지 false 유지
variable "enable_guardduty" {
  description = "GuardDuty 활성화 여부"
  type        = bool
  default     = false
}

variable "enable_access_analyzer" {
  description = "외부 접근 분석기 생성 여부"
  type        = bool
  default     = false
}

# 위협 탐지

# Security Hub CSPM 활성화 여부
variable "enable_securityhub" {
  description = "Security Hub CSPM 활성화 여부. Config 구성 완료 후 활성화"
  type        = bool
  default     = false
}

# Security Hub CSPM
resource "aws_securityhub_account" "main" {
  count = var.enable_securityhub ? 1 : 0

  # 사용할 점검 기준을 아래에서 직접 지정
  enable_default_standards = false
}

# 사용할 보안 점검 기준
resource "aws_securityhub_standards_subscription" "main" {
  for_each = var.enable_securityhub ? {
    fsbp = "arn:aws:securityhub:${var.aws_region}::standards/aws-foundational-security-best-practices/v/1.0.0"
    cis  = "arn:aws:securityhub:${var.aws_region}::standards/cis-aws-foundations-benchmark/v/5.0.0"
  } : {}

  standards_arn = each.value

  depends_on = [aws_securityhub_account.main]
}

# 심각도 7 이상인 GuardDuty 결과만 선택
resource "aws_cloudwatch_event_rule" "guardduty_high" {
  count = var.enable_guardduty ? 1 : 0

  name        = "${var.project_name}-guardduty-high"
  description = "GuardDuty findings with severity >= 7"
  state       = "ENABLED"

  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]

    detail = {
      severity = [{
        numeric = [">=", 7]
      }]
    }
  })
}

# 4.3에서 만드는 알림용 Lambda의 주소
variable "notification_lambda_arn" {
  description = "GuardDuty 결과를 처리할 알림용 Lambda의 ARN"
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition = !var.enable_guardduty || can(regex(
      "^arn:aws:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+$",
      var.notification_lambda_arn
    ))
    error_message = "GuardDuty 활성화 시 알림용 Lambda의 별칭 없는 함수 ARN을 입력해야 합니다."
  }
}

# 이 EventBridge 규칙이 Lambda를 호출하도록 허용
resource "aws_lambda_permission" "guardduty_eventbridge" {
  count = var.enable_guardduty ? 1 : 0

  statement_id  = "AllowGuardDutyEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = var.notification_lambda_arn
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.guardduty_high[0].arn
}

# 규칙에 맞는 결과를 보낼 대상
resource "aws_cloudwatch_event_target" "guardduty_lambda" {
  count = var.enable_guardduty ? 1 : 0

  rule      = aws_cloudwatch_event_rule.guardduty_high[0].name
  target_id = "guardduty-notification-lambda"
  arn       = var.notification_lambda_arn

  depends_on = [aws_lambda_permission.guardduty_eventbridge]
}

# 선택 기능: 기본적으로 생성하지 않음
variable "enable_macie" {
  description = "Macie 활성화 여부"
  type        = bool
  default     = false
}

resource "aws_macie2_account" "main" {
  count = var.enable_macie ? 1 : 0

  status = "ENABLED"
}
