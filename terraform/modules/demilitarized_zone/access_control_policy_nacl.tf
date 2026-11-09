# NACL 정책과 서브넷 연결
locals {
  public_ingress_rules = {
    NA01 = {
      rule_number = 100
      protocol    = "udp"
      from_port   = 1194
      to_port     = 1194
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
    NA02 = {
      rule_number = 110
      protocol    = "tcp"
      from_port   = 1024
      to_port     = 65535
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
    NA07 = {
      rule_number = 800
      protocol    = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_block  = var.web_server_subnet_cidr_block
      enabled     = var.install_mode
    }
    NA08 = {
      rule_number = 810
      protocol    = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_block  = var.web_server_subnet_cidr_block
      enabled     = var.install_mode
    }
  }

  public_egress_rules = {
    NA03 = {
      rule_number = 100
      protocol    = "udp"
      from_port   = 1024
      to_port     = 65535
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
    NA04 = {
      rule_number = 110
      protocol    = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_block  = var.internal_vpc_cidr_block
      enabled     = true
    }
    NA05 = {
      rule_number = 120
      protocol    = "tcp"
      from_port   = 22
      to_port     = 22
      cidr_block  = var.web_server_subnet_cidr_block
      enabled     = true
    }
    NA06 = {
      rule_number = 130
      protocol    = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
    NA09 = {
      rule_number = 800
      protocol    = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_block  = "0.0.0.0/0"
      enabled     = var.install_mode
    }
    NA10 = {
      rule_number = 810
      protocol    = "tcp"
      from_port   = 1024
      to_port     = 65535
      cidr_block  = var.web_server_subnet_cidr_block
      enabled     = var.install_mode
    }
  }

  transit_ingress_rules = {
    DT01 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }

  transit_egress_rules = {
    DT02 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }
}

resource "aws_network_acl" "public" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-public-nacl"
  }
}

resource "aws_network_acl_association" "public" {
  subnet_id      = aws_subnet.public.id
  network_acl_id = aws_network_acl.public.id
}

resource "aws_network_acl_rule" "public_ingress" {
  for_each = {
    for policy_id, rule in local.public_ingress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.public.id
  rule_number    = each.value.rule_number
  egress         = false
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl_rule" "public_egress" {
  for_each = {
    for policy_id, rule in local.public_egress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.public.id
  rule_number    = each.value.rule_number
  egress         = true
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl" "transit" {
  vpc_id = aws_vpc.dmz.id

  tags = {
    Name = "dmz-transit-nacl"
  }
}

resource "aws_network_acl_association" "transit" {
  subnet_id      = aws_subnet.transit.id
  network_acl_id = aws_network_acl.transit.id
}

resource "aws_network_acl_rule" "transit_ingress" {
  for_each = {
    for policy_id, rule in local.transit_ingress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.transit.id
  rule_number    = each.value.rule_number
  egress         = false
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl_rule" "transit_egress" {
  for_each = {
    for policy_id, rule in local.transit_egress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.transit.id
  rule_number    = each.value.rule_number
  egress         = true
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}
