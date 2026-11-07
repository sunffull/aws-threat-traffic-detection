# 리소스 생성 전에도 연결 여부를 판정할 수 있도록 ARN을 담은 객체의 유무로 분기
resource "aws_networkfirewall_logging_configuration" "network_firewall" {
  count = var.network_firewall == null ? 0 : 1

  firewall_arn = var.network_firewall.arn

  logging_configuration {
    log_destination_config {
      log_destination = {
        logGroup = aws_cloudwatch_log_group.logs["network_firewall_alert"].name
      }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }

    # Stateful 검사 경로를 확인할 수 있도록 FLOW도 별도 그룹에 기록
    log_destination_config {
      log_destination = {
        logGroup = aws_cloudwatch_log_group.logs["network_firewall_flow"].name
      }
      log_destination_type = "CloudWatchLogs"
      log_type             = "FLOW"
    }
  }

  depends_on = [aws_cloudwatch_log_resource_policy.firewall_log_delivery]
}

resource "aws_wafv2_web_acl_logging_configuration" "waf" {
  count = var.waf_web_acl == null ? 0 : 1

  resource_arn            = var.waf_web_acl.arn
  log_destination_configs = [aws_cloudwatch_log_group.logs["web_application_firewall"].arn]

  depends_on = [aws_cloudwatch_log_resource_policy.firewall_log_delivery]
}
