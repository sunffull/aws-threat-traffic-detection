locals {
  block_alarms = {
    waf_blocked              = "WAF 차단 요청"
    network_firewall_blocked = "Network Firewall 차단 경보"
  }

  block_alarm_names = {
    for key in keys(local.block_alarms) : key => "${var.project_name}-${key}"
  }
}

resource "aws_sns_topic" "security_alarms" {
  #checkov:skip=CKV_AWS_26: TODO - WBS 3.3 고객 관리형 KMS 키와 정책 준비 후 SNS 토픽의 kms_master_key_id에 연결

  name = "${var.project_name}-security-alarms"
}

resource "aws_sns_topic_policy" "security_alarms" {
  arn = aws_sns_topic.security_alarms.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "cloudwatch.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.security_alarms.arn
      Condition = {
        ArnEquals = {
          "aws:SourceArn" = [
            for name in values(local.block_alarm_names) :
            "arn:${local.partition}:cloudwatch:${var.aws_region}:${local.account_id}:alarm:${name}"
          ]
        }
      }
    }]
  })
}

resource "aws_cloudwatch_metric_alarm" "blocked_events" {
  for_each = local.block_alarms

  alarm_name          = local.block_alarm_names[each.key]
  alarm_description   = "${each.value}가 1분 동안 임계값 이상이면 통보"
  namespace           = local.metric_namespace
  metric_name         = aws_cloudwatch_log_metric_filter.security[each.key].metric_transformation[0].name
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = var.monitoring.blocked_events_threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alarms.arn]

  depends_on = [aws_sns_topic_policy.security_alarms]
}
