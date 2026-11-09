# 로그 그룹과 전달 권한은 3.2에서 만든다. 이 모듈은 전송 설정만 관리한다.
# 객체의 유무로 생성을 결정하여 apply까지 알 수 없는 이름으로 count를 판단하지 않는다.
resource "aws_networkfirewall_logging_configuration" "main" {
  count        = var.log_groups == null ? 0 : 1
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
