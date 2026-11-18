locals {
  # HOME_NET에는 VPN 사용자 대역을 포함하지 않는다.
  home_networks = [var.dmz_vpc_cidr_block, var.internal_vpc_cidr_block]

  rule_ip_sets = {
    HOME_NET     = local.home_networks
    VPN_NET      = [var.vpn_client_cidr_block]
    ATTACK_NET   = [cidrsubnet(var.vpn_client_cidr_block, 8, 1)]
    ADMIN_NET    = [cidrsubnet(var.vpn_client_cidr_block, 8, 0)]
    INTERNAL_NET = [var.internal_vpc_cidr_block]
    WEB_NET      = [var.web_server_subnet_cidr_block]
    # HOME_NET 반전만 사용하면 VPN까지 인터넷에 포함되므로 네 대역을 제외한다.
    INTERNET_NET = [
      "!${var.dmz_vpc_cidr_block}",
      "!${var.internal_vpc_cidr_block}",
      "!${aws_vpc.inspection.cidr_block}",
      "!${var.vpn_client_cidr_block}",
    ]
  }
}

resource "aws_networkfirewall_rule_group" "base" {
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name        = "${var.project_name}-base-pass"
  description = "Baseline VPN access and temporary package installation traffic"
  type        = "STATEFUL"
  capacity    = 100

  rule_group {
    rule_variables {
      dynamic "ip_sets" {
        for_each = local.rule_ip_sets
        content {
          key = ip_sets.key
          ip_set {
            definition = ip_sets.value
          }
        }
      }
    }
    rules_source {
      rules_string = templatefile("${path.module}/rules/base.rules.tftpl", {
        install_mode = var.install_mode
      })
    }
    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
  }

  tags = { Name = "${var.project_name}-base-pass" }
}

resource "aws_networkfirewall_rule_group" "detection" {
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name        = "${var.project_name}-detection"
  description = "VPN activity monitoring and internal internet egress controls"
  type        = "STATEFUL"
  capacity    = 100

  rule_group {
    rule_variables {
      dynamic "ip_sets" {
        for_each = local.rule_ip_sets
        content {
          key = ip_sets.key
          ip_set {
            definition = ip_sets.value
          }
        }
      }
    }
    rules_source {
      rules_string = file("${path.module}/rules/detection.rules")
    }
    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
  }

  tags = { Name = "${var.project_name}-detection" }
}

resource "aws_networkfirewall_firewall_policy" "main" {
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name = "${var.project_name}-firewall-policy"

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]
    stateful_default_actions           = ["aws:drop_strict", "aws:alert_strict"]

    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }
    stateful_rule_group_reference {
      priority     = 100
      resource_arn = aws_networkfirewall_rule_group.base.arn
    }
    # 탐지 그룹을 꺼도 기본 통행 이외의 트래픽을 거부하는 동작은 유지한다.
    dynamic "stateful_rule_group_reference" {
      for_each = var.enable_detection_rules ? [true] : []
      content {
        priority     = 200
        resource_arn = aws_networkfirewall_rule_group.detection.arn
      }
    }
  }

  tags = { Name = "${var.project_name}-firewall-policy" }
}

resource "aws_networkfirewall_firewall" "main" {
  #checkov:skip=CKV2_AWS_63: 로그 전송은 logging 모듈에서 동일 방화벽 ARN으로 관리하며 Checkov가 모듈 간 연결을 추적하지 못함

  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name                = "${var.project_name}-network-firewall"
  vpc_id              = aws_vpc.inspection.id
  firewall_policy_arn = aws_networkfirewall_firewall_policy.main.arn

  subnet_mapping {
    subnet_id = aws_subnet.firewall.id
  }

  delete_protection                 = true
  firewall_policy_change_protection = true
  subnet_change_protection          = true

  tags = { Name = "${var.project_name}-network-firewall" }
}

locals {
  # sync_states는 집합이므로 순서로 AZ를 추측하지 않고 대상 AZ를 선택한다.
  firewall_endpoint_id = one([
    for state in aws_networkfirewall_firewall.main.firewall_status[0].sync_states :
    state.attachment[0].endpoint_id
    if state.availability_zone == aws_subnet.firewall.availability_zone
  ])
}
