# 3.7 관리형 탐지. 엔진은 AWS, 활성화 범위·권한·연결은 프로젝트가 구성.
# 제15조①1 관련 구현. 실제 법률 준수 판정은 이 코드만으로 하지 않음.
data "aws_partition" "current" {}

data "aws_caller_identity" "detection_account" {
  count = var.enable_guardduty || var.enable_securityhub || var.enable_macie ? 1 : 0
}

resource "aws_guardduty_detector" "threat_detection" {
  #checkov:skip=CKV2_AWS_3:WBS 4.6 시연 당일에만 GuardDuty 탐지기를 생성하며 생성 시 활성화합니다.
  count  = var.enable_guardduty ? 1 : 0
  enable = true
  tags   = { Name = "${var.project_name}-guardduty" }
}

# 기본 데이터 소스만 사용. 불필요한 추가 보호 계획은 명시적으로 비활성화.
resource "aws_guardduty_detector_feature" "additional_protection" {
  for_each = var.enable_guardduty ? toset([
    "S3_DATA_EVENTS", "EKS_AUDIT_LOGS", "EBS_MALWARE_PROTECTION",
    "RDS_LOGIN_EVENTS", "EKS_RUNTIME_MONITORING", "LAMBDA_NETWORK_LOGS",
    "RUNTIME_MONITORING"
  ]) : toset([])
  detector_id = aws_guardduty_detector.threat_detection[0].id
  name        = each.key
  status      = "DISABLED"
}

resource "aws_accessanalyzer_analyzer" "external_access" {
  count         = var.enable_access_analyzer ? 1 : 0
  analyzer_name = "${var.project_name}-external-access"
  type          = "ACCOUNT"
  tags          = { Name = "${var.project_name}-external-access" }
}

resource "aws_securityhub_account" "security_posture" {
  count                    = var.enable_securityhub ? 1 : 0
  enable_default_standards = false
  depends_on               = [aws_config_configuration_recorder_status.resource_recording]
}

resource "aws_securityhub_standards_subscription" "security_standards" {
  for_each = var.enable_securityhub ? {
    foundational_security_best_practices = "arn:${data.aws_partition.current.partition}:securityhub:${var.aws_region}::standards/aws-foundational-security-best-practices/v/1.0.0"
    cis_aws_foundations                  = "arn:${data.aws_partition.current.partition}:securityhub:${var.aws_region}::standards/cis-aws-foundations-benchmark/v/5.0.0"
  } : {}
  standards_arn = each.value
  depends_on    = [aws_securityhub_account.security_posture]
}

resource "aws_cloudwatch_event_rule" "guardduty_high_severity" {
  count       = var.enable_guardduty ? 1 : 0
  name        = "${var.project_name}-guardduty-high"
  description = "GuardDuty findings with severity >= 7"
  state       = "ENABLED"
  event_pattern = jsonencode({
    source        = ["aws.guardduty"]
    "detail-type" = ["GuardDuty Finding"]
    detail        = { severity = [{ numeric = [">=", 7] }] }
  })
}

resource "aws_lambda_permission" "guardduty_notification" {
  count         = var.enable_guardduty ? 1 : 0
  statement_id  = "AllowGuardDutyEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = var.notification_lambda_arn
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.guardduty_high_severity[0].arn
}

resource "aws_cloudwatch_event_target" "guardduty_notification" {
  count      = var.enable_guardduty ? 1 : 0
  rule       = aws_cloudwatch_event_rule.guardduty_high_severity[0].name
  target_id  = "guardduty-notification-lambda"
  arn        = var.notification_lambda_arn
  depends_on = [aws_lambda_permission.guardduty_notification]
}
