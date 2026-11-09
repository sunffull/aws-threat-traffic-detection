# NACL 정책과 서브넷 연결
locals {
  inspection_ingress_rules = {
    IT01 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }

  inspection_egress_rules = {
    IT02 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }
}

resource "aws_network_acl" "inspection" {
  vpc_id = aws_vpc.inspection.id

  tags = {
    Name = "inspection-nacl"
  }
}

resource "aws_network_acl_association" "inspection" {
  for_each = {
    transit  = aws_subnet.transit.id
    firewall = aws_subnet.firewall.id
  }

  subnet_id      = each.value
  network_acl_id = aws_network_acl.inspection.id
}

resource "aws_network_acl_rule" "inspection_ingress" {
  for_each = {
    for policy_id, rule in local.inspection_ingress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.inspection.id
  rule_number    = each.value.rule_number
  egress         = false
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl_rule" "inspection_egress" {
  for_each = {
    for policy_id, rule in local.inspection_egress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.inspection.id
  rule_number    = each.value.rule_number
  egress         = true
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}
