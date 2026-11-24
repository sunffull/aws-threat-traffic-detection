data "aws_partition" "security_notifications" {}

data "aws_caller_identity" "security_notifications" {
  count = var.enable_security_notifications ? 1 : 0
}

locals {
  security_notification_name = "${var.project_name}-security-notifications"
  subscribe_security_alarms  = var.enable_security_notifications && var.enable_notification_alarm_subscription
}

resource "aws_cloudwatch_log_group" "security_notifications" {
  #checkov:skip=CKV_AWS_338:시연 증적의 보존 기간은 30일로 정했다.
  count             = var.enable_security_notifications ? 1 : 0
  name              = "/aws/lambda/${local.security_notification_name}"
  retention_in_days = 30
  kms_key_id        = var.kms_key_arn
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
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.security_notifications[0].arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Encrypt", "kms:GenerateDataKey*", "kms:Describe*"]
        Resource = var.kms_key_arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = "logs.${var.aws_region}.${data.aws_partition.security_notifications.dns_suffix}"
          }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter"]
        Resource = "arn:${data.aws_partition.security_notifications.partition}:ssm:${var.aws_region}:${data.aws_caller_identity.security_notifications[0].account_id}:parameter/${trimprefix(var.slack_webhook_parameter_name, "/")}"
      }
    ]
  })
}

data "archive_file" "security_notifications" {
  count            = var.enable_security_notifications ? 1 : 0
  type             = "zip"
  source_file      = "${path.module}/lambda_src/slack_notifier.py"
  output_file_mode = "0644"
  output_path      = "${path.root}/build/${local.security_notification_name}.zip"
}

resource "aws_lambda_function" "security_notifications" {
  #checkov:skip=CKV_AWS_272:시연용 Lambda 패키지는 코드 리뷰와 CI에서 확인한다.
  #checkov:skip=CKV_AWS_116:시연 범위에 별도 실패 처리 큐를 포함하지 않는다.
  #checkov:skip=CKV_AWS_117:Slack 웹훅에 연결하려고 Lambda를 VPC 밖에 둔다.
  #checkov:skip=CKV_AWS_50:시연 중 오류는 Lambda 로그에서 확인한다.
  #checkov:skip=CKV_AWS_115:시연 계정의 동시 실행 한도 10을 공유한다.
  count            = var.enable_security_notifications ? 1 : 0
  function_name    = local.security_notification_name
  role             = aws_iam_role.security_notifications[0].arn
  runtime          = "python3.13"
  handler          = "slack_notifier.send_slack_notifications"
  timeout          = 20
  filename         = data.archive_file.security_notifications[0].output_path
  source_code_hash = data.archive_file.security_notifications[0].output_base64sha256

  kms_key_arn = var.kms_key_arn

  environment {
    variables = { SLACK_WEBHOOK_PARAMETER_NAME = var.slack_webhook_parameter_name }
  }

  lifecycle {
    precondition {
      condition     = can(regex("^([A-Za-z0-9_.-]+|(/[A-Za-z0-9_.-]+)+)$", var.slack_webhook_parameter_name))
      error_message = "알림 활성화 시 Slack 웹훅을 저장한 SSM 파라미터 이름이 필요합니다."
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
  source_arn    = var.security_alarm_topic_arn
}

resource "aws_sns_topic_subscription" "security_alarms_lambda" {
  count     = local.subscribe_security_alarms ? 1 : 0
  topic_arn = var.security_alarm_topic_arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.security_notifications[0].arn

  depends_on = [aws_lambda_permission.security_alarms_sns]
}

locals {
  firewall_block_log_groups = var.enable_security_notifications ? {
    for key in keys(var.blocked_log_patterns) :
    key => var.log_groups[key]
  } : {}
}

resource "aws_lambda_permission" "firewall_block_logs" {
  for_each       = local.firewall_block_log_groups
  statement_id   = "AllowCloudWatchLogs-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.security_notifications[0].function_name
  principal      = "logs.amazonaws.com"
  source_arn     = "${trimsuffix(each.value.arn, ":*")}:*"
  source_account = split(":", each.value.arn)[4]
}

resource "aws_cloudwatch_log_subscription_filter" "firewall_block_logs" {
  for_each = local.firewall_block_log_groups

  name            = "${local.security_notification_name}-${each.key}"
  log_group_name  = each.value.name
  filter_pattern  = var.blocked_log_patterns[each.key]
  destination_arn = aws_lambda_function.security_notifications[0].arn

  depends_on = [aws_lambda_permission.firewall_block_logs]
}
