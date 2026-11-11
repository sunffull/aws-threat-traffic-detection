variable "enable_security_notifications" {
  description = "WBS 4.3 Slack 알림 Lambda 생성 여부"
  type        = bool
  default     = false
}

variable "slack_webhook_secret_arn" {
  description = "Slack 웹훅 URL을 저장한 기존 Secrets Manager 시크릿 ARN"
  type        = string
  default     = ""
}

variable "slack_webhook_kms_key_arn" {
  description = "시크릿을 고객 관리형 키로 암호화한 경우의 KMS 키 ARN"
  type        = string
  default     = ""
}

variable "enable_notification_alarm_subscription" {
  description = "3.2 차단 알람 SNS를 Lambda에 연결할지 여부"
  type        = bool
  default     = false
}

variable "notification_alarm_topic_arn" {
  description = "3.2 차단 알람 SNS 토픽 ARN"
  type        = string
  default     = ""
}

locals {
  security_notification_name = "${var.project_name}-security-notifications"
  subscribe_security_alarms  = var.enable_security_notifications && var.enable_notification_alarm_subscription
}

resource "aws_cloudwatch_log_group" "security_notifications" {
  count             = var.enable_security_notifications ? 1 : 0
  name              = "/aws/lambda/${local.security_notification_name}"
  retention_in_days = 30
}

resource "aws_iam_role" "security_notifications" {
  count = var.enable_security_notifications ? 1 : 0
  name  = local.security_notification_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "security_notifications" {
  count = var.enable_security_notifications ? 1 : 0
  name  = local.security_notification_name
  role  = aws_iam_role.security_notifications[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.security_notifications[0].arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = var.slack_webhook_secret_arn
      }
      ], var.slack_webhook_kms_key_arn != "" ? [{
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = var.slack_webhook_kms_key_arn
    }] : [])
  })
}

resource "aws_lambda_function" "security_notifications" {
  count            = var.enable_security_notifications ? 1 : 0
  function_name    = local.security_notification_name
  role             = aws_iam_role.security_notifications[0].arn
  runtime          = "python3.13"
  handler          = "handler.handler"
  timeout          = 20
  filename         = "${path.module}/notification/handler.zip"
  source_code_hash = filebase64sha256("${path.module}/notification/handler.zip")

  environment {
    variables = { SLACK_WEBHOOK_SECRET_ARN = var.slack_webhook_secret_arn }
  }

  lifecycle {
    precondition {
      condition     = can(regex("^arn:aws:secretsmanager:", var.slack_webhook_secret_arn))
      error_message = "알림 활성화 시 Slack 웹훅을 저장한 Secrets Manager 시크릿 ARN이 필요합니다."
    }
  }

  depends_on = [aws_iam_role_policy.security_notifications]
}

resource "aws_lambda_permission" "security_alarms_sns" {
  count         = local.subscribe_security_alarms ? 1 : 0
  statement_id  = "AllowSecurityAlarmsSNS"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.security_notifications[0].function_name
  principal     = "sns.amazonaws.com"
  source_arn    = var.notification_alarm_topic_arn
}

resource "aws_sns_topic_subscription" "security_alarms_lambda" {
  count     = local.subscribe_security_alarms ? 1 : 0
  topic_arn = var.notification_alarm_topic_arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.security_notifications[0].arn

  depends_on = [aws_lambda_permission.security_alarms_sns]
}

output "security_notification_lambda_arn" {
  description = "3.7 GuardDuty EventBridge 규칙이 호출할 Lambda ARN"
  value       = try(aws_lambda_function.security_notifications[0].arn, null)
}
