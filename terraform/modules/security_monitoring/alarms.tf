locals {
  blocked_metrics = {
    waf_blocked               = "WAF 차단 요청"
    network_firewall_blocked  = "Network Firewall 차단 경보"
    network_firewall_detected = "Network Firewall 탐지 경보"
  }

  block_alarm_names = {
    for key in keys(local.blocked_metrics) : key => "${var.project_name}-${key}"
  }
}

resource "aws_sns_topic" "security_alarms" {
  name              = "${var.project_name}-security-alarms"
  kms_master_key_id = var.kms_key_arn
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
  for_each = local.blocked_metrics

  alarm_name          = local.block_alarm_names[each.key]
  alarm_description   = "${each.value}가 1분 동안 임계값 이상이면 통보"
  namespace           = local.metric_namespace
  metric_name         = aws_cloudwatch_log_metric_filter.security[each.key].metric_transformation[0].name
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = each.key == "network_firewall_blocked" ? var.monitoring.blocked_events_threshold : 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alarms.arn]

  depends_on = [aws_sns_topic_policy.security_alarms]
}
