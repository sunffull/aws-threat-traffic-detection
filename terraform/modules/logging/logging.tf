locals {
  log_group_names = {
    network_firewall_alert = "/${var.project_name}/nfw-alert"
    network_firewall_flow  = "/${var.project_name}/nfw-flow"
    # WAF는 aws-waf-logs-로 시작하는 로그 그룹만 대상으로 허용
    web_application_firewall = "aws-waf-logs-${var.project_name}"
    vpc_flow                 = "/${var.project_name}/vpc-flow"
    vpn                      = "/${var.project_name}/vpn"
  }
}

resource "aws_cloudwatch_log_group" "logs" {
  for_each = local.log_group_names

  name = each.value

  # 시연 로그를 최종 보고서 작성 기간에도 조회할 수 있도록 30일 보존
  retention_in_days = 30
}
