resource "aws_flow_log" "vpc" {
  for_each = var.vpc_ids

  vpc_id                   = each.value
  iam_role_arn             = aws_iam_role.vpc_flow_logs.arn
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.logs["vpc_flow"].arn
  traffic_type             = "ALL"
  max_aggregation_interval = 60

  tags = {
    Name = "${var.project_name}-${each.key}-flow-log"
  }

  depends_on = [aws_iam_role_policy.vpc_flow_logs]
}
