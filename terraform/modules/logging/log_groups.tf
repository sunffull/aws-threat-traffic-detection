locals {
  log_group_names = {
    cloudtrail             = "/${var.project_name}/cloudtrail"
    network_firewall_alert = "/${var.project_name}/nfw-alert"
    network_firewall_flow  = "/${var.project_name}/nfw-flow"
    # WAF는 aws-waf-logs-로 시작하는 로그 그룹만 대상으로 허용
    web_application_firewall = "aws-waf-logs-${var.project_name}"
    vpc_flow                 = "/${var.project_name}/vpc-flow"
    vpn                      = "/${var.project_name}/vpn"
  }
}

resource "aws_cloudwatch_log_group" "logs" {
  #checkov:skip=CKV_AWS_338: 시연 전용 환경으로, 시연 로그를 최종 보고서 작성 기간까지 조회할 수 있도록 30일 보존

  for_each = local.log_group_names

  name = each.value

  retention_in_days = 30
  kms_key_id        = var.kms_key_arn
}

resource "aws_cloudwatch_log_resource_policy" "firewall_log_delivery" {
  policy_name = "${var.project_name}-firewall-log-delivery"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowFirewallLogDelivery"
      Effect    = "Allow"
      Principal = { Service = "delivery.logs.amazonaws.com" }
      Action    = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = [
        for log_type in ["network_firewall_alert", "network_firewall_flow", "web_application_firewall"] :
        "${aws_cloudwatch_log_group.logs[log_type].arn}:log-stream:*"
      ]
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account_id }
        ArnLike      = { "aws:SourceArn" = "arn:${local.partition}:logs:${var.aws_region}:${local.account_id}:*" }
      }
    }]
  })
}
