# 로그 그룹과 전달 권한은 3.2에서 만든다. 이 모듈은 전송 설정만 관리한다.
# 통합된 logging 모듈의 목적지를 필수로 전달받아 전송 설정 누락을 막는다.
resource "aws_networkfirewall_logging_configuration" "main" {
  firewall_arn = aws_networkfirewall_firewall.main.arn

  logging_configuration {
    log_destination_config {
      log_destination      = { logGroup = var.log_groups.alert_name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }
    log_destination_config {
      log_destination      = { logGroup = var.log_groups.flow_name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "FLOW"
    }
  }
}
