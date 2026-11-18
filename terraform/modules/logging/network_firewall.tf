resource "aws_networkfirewall_logging_configuration" "main" {
  firewall_arn = var.network_firewall_arn

  logging_configuration {
    log_destination_config {
      log_destination      = { logGroup = aws_cloudwatch_log_group.logs["network_firewall_alert"].name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }
    log_destination_config {
      log_destination      = { logGroup = aws_cloudwatch_log_group.logs["network_firewall_flow"].name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "FLOW"
    }
  }

  depends_on = [aws_cloudwatch_log_resource_policy.firewall_log_delivery]
}
