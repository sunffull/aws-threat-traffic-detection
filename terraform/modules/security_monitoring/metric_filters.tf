locals {
  metric_namespace = "${var.project_name}/SecurityMonitoring"

  waf_block_condition              = "$.action = \"BLOCK\""
  network_firewall_block_condition = "$.event.alert.action = \"blocked\""

  request_metrics = {
    waf_blocked = {
      log_group = "web_application_firewall"
      name      = "WafBlockedRequests"
      pattern   = "{ ${local.waf_block_condition} }"
    }
    waf_allowed = {
      log_group = "web_application_firewall"
      name      = "WafAllowedRequests"
      pattern   = "{ $.action = \"ALLOW\" }"
    }
    network_firewall_blocked = {
      log_group = "network_firewall_alert"
      name      = "NetworkFirewallBlockedAlerts"
      pattern   = "{ ${local.network_firewall_block_condition} }"
    }
    network_firewall_detected = {
      log_group = "network_firewall_alert"
      name      = "NetworkFirewallDetectedAlerts"
      pattern   = "{ $.event.alert.action = \"allowed\" }"
    }
  }

  scenario_metrics = merge(
    {
      for scenario, rule_id in var.monitoring.waf_rule_ids : "waf-${scenario}" => {
        log_group = "web_application_firewall"
        name      = "WafBlocked-${scenario}"
        pattern   = "{ ${local.waf_block_condition} && $.terminatingRuleId = ${jsonencode(rule_id)} }"
      }
    },
    {
      for scenario, signature_id in var.monitoring.network_firewall_signature_ids : "network-firewall-${scenario}" => {
        log_group = "network_firewall_alert"
        name      = "NetworkFirewallBlocked-${scenario}"
        pattern   = "{ $.event.alert.signature_id = ${signature_id} }"
      }
    }
  )
}

resource "aws_cloudwatch_log_metric_filter" "security" {
  for_each = merge(local.request_metrics, local.scenario_metrics)

  name           = each.value.name
  log_group_name = var.log_groups[each.value.log_group].name
  pattern        = each.value.pattern

  metric_transformation {
    namespace     = local.metric_namespace
    name          = each.value.name
    value         = "1"
    default_value = 0
    unit          = "Count"
  }
}
