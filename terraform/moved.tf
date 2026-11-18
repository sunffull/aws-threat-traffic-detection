moved {
  from = module.network_firewall.aws_networkfirewall_rule_group.base
  to   = module.inspection_network.aws_networkfirewall_rule_group.base
}

moved {
  from = module.network_firewall.aws_networkfirewall_rule_group.detection
  to   = module.inspection_network.aws_networkfirewall_rule_group.detection
}

moved {
  from = module.network_firewall.aws_networkfirewall_firewall_policy.main
  to   = module.inspection_network.aws_networkfirewall_firewall_policy.main
}

moved {
  from = module.network_firewall.aws_networkfirewall_firewall.main
  to   = module.inspection_network.aws_networkfirewall_firewall.main
}

moved {
  from = module.network_firewall.aws_route.transit_to_firewall
  to   = module.inspection_network.aws_route.transit_to_firewall
}

moved {
  from = module.network_firewall.aws_networkfirewall_logging_configuration.main[0]
  to   = module.inspection_network.aws_networkfirewall_logging_configuration.main
}

moved {
  from = module.inspection_network.aws_networkfirewall_logging_configuration.main
  to   = module.logging.aws_networkfirewall_logging_configuration.main
}
