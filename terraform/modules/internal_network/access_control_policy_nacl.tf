# NACL 정책과 서브넷 연결
locals {
  # NACL은 Prefix List ID를 지원하지 않으므로 CIDR별 규칙을 생성한다.
  s3_nacl_cidrs = tolist(data.aws_prefix_list.s3.cidr_blocks)

  private_2a_ingress_rules = merge(
    {
      IA01 = {
        rule_number = 100
        protocol    = "tcp"
        from_port   = 80
        to_port     = 80
        cidr_block  = var.vpn_client_cidr_block
        enabled     = true
      }
      IA02 = {
        rule_number = 110
        protocol    = "tcp"
        from_port   = 22
        to_port     = 22
        cidr_block  = cidrsubnet(var.vpn_client_cidr_block, 8, 0)
        enabled     = true
      }
      IA03 = {
        rule_number = 120
        protocol    = "tcp"
        from_port   = 80
        to_port     = 80
        cidr_block  = aws_subnet.private_2c.cidr_block
        enabled     = true
      }
      IA11 = {
        rule_number = 130
        protocol    = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_block  = var.vpn_client_cidr_block
        enabled     = true
      }
      IA12 = {
        rule_number = 140
        protocol    = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_block  = aws_subnet.private_2c.cidr_block
        enabled     = true
      }
      IA10 = {
        rule_number = 800
        protocol    = "tcp"
        from_port   = 1024
        to_port     = 65535
        cidr_block  = "0.0.0.0/0"
        enabled     = var.install_mode
      }
    },
    {
      for index, cidr in local.s3_nacl_cidrs : format("IA07-%02d", index + 1) => {
        rule_number = 200 + index * 10
        protocol    = "tcp"
        from_port   = 1024
        to_port     = 65535
        cidr_block  = cidr
        enabled     = true
      }
    }
  )

  private_2a_egress_rules = merge(
    {
      IA04 = {
        rule_number = 100
        protocol    = "tcp"
        from_port   = 1024
        to_port     = 65535
        cidr_block  = var.vpn_client_cidr_block
        enabled     = true
      }
      IA05 = {
        rule_number = 110
        protocol    = "tcp"
        from_port   = 1024
        to_port     = 65535
        cidr_block  = aws_subnet.private_2c.cidr_block
        enabled     = true
      }
      IA08 = {
        rule_number = 800
        protocol    = "tcp"
        from_port   = 80
        to_port     = 80
        cidr_block  = "0.0.0.0/0"
        enabled     = var.install_mode
      }
      IA09 = {
        rule_number = 810
        protocol    = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_block  = "0.0.0.0/0"
        enabled     = var.install_mode
      }
    },
    {
      for index, cidr in local.s3_nacl_cidrs : format("IA06-%02d", index + 1) => {
        rule_number = 200 + index * 10
        protocol    = "tcp"
        from_port   = 443
        to_port     = 443
        cidr_block  = cidr
        enabled     = true
      }
    }
  )

  private_2c_ingress_rules = {
    IC01 = {
      rule_number = 100
      protocol    = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_block  = var.vpn_client_cidr_block
      enabled     = true
    }
    IC02 = {
      rule_number = 110
      protocol    = "tcp"
      from_port   = 1024
      to_port     = 65535
      cidr_block  = aws_subnet.private_2a.cidr_block
      enabled     = true
    }
    IC05 = {
      rule_number = 120
      protocol    = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_block  = var.vpn_client_cidr_block
      enabled     = true
    }
  }

  private_2c_egress_rules = {
    IC03 = {
      rule_number = 100
      protocol    = "tcp"
      from_port   = 80
      to_port     = 80
      cidr_block  = aws_subnet.private_2a.cidr_block
      enabled     = true
    }
    IC04 = {
      rule_number = 110
      protocol    = "tcp"
      from_port   = 1024
      to_port     = 65535
      cidr_block  = var.vpn_client_cidr_block
      enabled     = true
    }
    IC06 = {
      rule_number = 120
      protocol    = "tcp"
      from_port   = 443
      to_port     = 443
      cidr_block  = aws_subnet.private_2a.cidr_block
      enabled     = true
    }
  }

  transit_ingress_rules = {
    NT01 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }

  transit_egress_rules = {
    NT02 = {
      rule_number = 100
      protocol    = "-1"
      from_port   = null
      to_port     = null
      cidr_block  = "0.0.0.0/0"
      enabled     = true
    }
  }
}

resource "aws_network_acl" "private_2a" {
  vpc_id     = aws_vpc.internal.id
  subnet_ids = [aws_subnet.private_2a.id]

  tags = {
    Name = "internal-private-nacl-2a"
  }
}

resource "aws_network_acl_rule" "private_2a_ingress" {
  for_each = {
    for policy_id, rule in local.private_2a_ingress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.private_2a.id
  rule_number    = each.value.rule_number
  egress         = false
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl_rule" "private_2a_egress" {
  for_each = {
    for policy_id, rule in local.private_2a_egress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.private_2a.id
  rule_number    = each.value.rule_number
  egress         = true
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl" "private_2c" {
  vpc_id     = aws_vpc.internal.id
  subnet_ids = [aws_subnet.private_2c.id]

  tags = {
    Name = "internal-private-nacl-2c"
  }
}

resource "aws_network_acl_rule" "private_2c_ingress" {
  for_each = {
    for policy_id, rule in local.private_2c_ingress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.private_2c.id
  rule_number    = each.value.rule_number
  egress         = false
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl_rule" "private_2c_egress" {
  for_each = {
    for policy_id, rule in local.private_2c_egress_rules : policy_id => rule if rule.enabled
  }

  network_acl_id = aws_network_acl.private_2c.id
  rule_number    = each.value.rule_number
  egress         = true
  protocol       = each.value.protocol
  rule_action    = "allow"
  cidr_block     = each.value.cidr_block
  from_port      = each.value.from_port
  to_port        = each.value.to_port
}

resource "aws_network_acl" "transit" {
  vpc_id = aws_vpc.internal.id

  subnet_ids = [
    aws_subnet.transit_2a.id,
    aws_subnet.transit_2c.id,
  ]

  tags = {
    Name = "internal-transit-nacl"
  }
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
