locals {
  log_group_names = {
    network_firewall_alert   = "/${var.project_name}/nfw-alert"
    network_firewall_flow    = "/${var.project_name}/nfw-flow"
    web_application_firewall = "aws-waf-logs-${var.project_name}"
    vpc_flow                 = "/${var.project_name}/vpc-flow"
    vpn                      = "/${var.project_name}/vpn"
  }
}

resource "aws_cloudwatch_log_group" "logs" {
  for_each = local.log_group_names

  name              = each.value
  retention_in_days = 30
}
