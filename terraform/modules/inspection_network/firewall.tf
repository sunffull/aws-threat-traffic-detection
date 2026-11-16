locals {
  # HOME_NET에는 VPN 사용자 대역을 포함하지 않는다.
  home_networks = [var.dmz_vpc_cidr_block, var.internal_vpc_cidr_block]

  # 관리 VPN /24 계산은 PR #13의 보안 그룹과 같은 방식을 사용한다.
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

# 두 그룹 모두 생성해 4.1 담당자가 탐지 그룹의 참조 여부와 별개로 룰을 관리한다.
resource "aws_networkfirewall_rule_group" "base" {
  # 고객 관리형 KMS 키로 방화벽 리소스의 저장 데이터를 암호화한다.
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name        = "${var.project_name}-base-pass"
  description = "Always-on base pass rules and conditional installation rules"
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
  # 고객 관리형 KMS 키로 방화벽 리소스의 저장 데이터를 암호화한다.
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name        = "${var.project_name}-detection"
  description = "Initial detection rules to be refined in WBS 4.1"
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
  # 고객 관리형 KMS 키로 방화벽 리소스의 저장 데이터를 암호화한다.
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name = "${var.project_name}-firewall-policy"

  firewall_policy {
    # 별도의 stateless 규칙 없이 모든 패킷을 stateful 엔진으로 전달한다.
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
  # 고객 관리형 KMS 키로 방화벽 리소스의 저장 데이터를 암호화한다.
  encryption_configuration {
    key_id = var.kms_key_arn
    type   = "CUSTOMER_KMS"
  }
  name                = "${var.project_name}-network-firewall"
  vpc_id              = aws_vpc.inspection.id
  firewall_policy_arn = aws_networkfirewall_firewall_policy.main.arn

  # 기존 2a 전용 서브넷에 배치한다. 엔드포인트는 AWS가 생성한다.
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
