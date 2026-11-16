# 별도 방화벽 모듈로 배포한 state가 있어도 검사망 이동만으로 재생성하지 않도록 한다.
# 이전 주소가 state에 없으면 해당 moved 블록은 적용할 대상 없이 유지된다.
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
