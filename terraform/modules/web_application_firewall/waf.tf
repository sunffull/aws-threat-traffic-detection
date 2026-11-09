locals {
  web_acl_name = "${var.project_name}-web-acl"

  # 룰 이름이 WAF 로그 terminatingRuleId로 남아 3.2 지표 필터·4.3 알림에서 그대로 쓰임
  login_rate_limit_rule_name = "login-rate-limit"
}

resource "aws_wafv2_web_acl" "web_acl" {
  name        = local.web_acl_name
  description = "Web request inspection in front of the internal ALB"
  scope       = "REGIONAL"

  # 기본 차단이면 정상 화면도 막히므로 허용 후 룰에 걸린 요청만 차단(응답 코드는 기본 403)
  default_action {
    allow {}
  }

  # 일반 웹 공격(XSS·LFI·RFI 등) 차단
  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 10

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # SQL 인젝션 차단
  rule {
    name     = "AWSManagedRulesSQLiRuleSet"
    priority = 20

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesSQLiRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesSQLiRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # 알려진 악성 입력(Log4j 등) 차단
  rule {
    name     = "AWSManagedRulesKnownBadInputsRuleSet"
    priority = 30

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesKnownBadInputsRuleSet"
      sampled_requests_enabled   = true
    }
  }

  # 시나리오2(웹): VPN이 NAT를 하지 않아 ALB가 보는 출발지 IP가 사용자별로 구분됨
  rule {
    name     = local.login_rate_limit_rule_name
    priority = 40

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = var.login_rate_limit.limit
        evaluation_window_sec = var.login_rate_limit.evaluation_window_sec
        aggregate_key_type    = "IP"

        # 로그인 페이지의 css·이미지 요청은 빼고 로그인 시도(POST)만 셈
        scope_down_statement {
          and_statement {
            statement {
              byte_match_statement {
                search_string         = "POST"
                positional_constraint = "EXACTLY"

                field_to_match {
                  method {}
                }

                text_transformation {
                  priority = 0
                  type     = "NONE"
                }
              }
            }

            statement {
              byte_match_statement {
                search_string         = var.login_rate_limit.uri_path
                positional_constraint = "ENDS_WITH"

                field_to_match {
                  uri_path {}
                }

                text_transformation {
                  priority = 0
                  type     = "LOWERCASE"
                }
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = local.login_rate_limit_rule_name
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = local.web_acl_name
    sampled_requests_enabled   = true
  }
}

# WAF는 EC2에 직접 붙지 않으므로 3.1의 내부 ALB에 연결
resource "aws_wafv2_web_acl_association" "load_balancer" {
  count = var.load_balancer == null ? 0 : 1

  resource_arn = var.load_balancer.arn
  web_acl_arn  = aws_wafv2_web_acl.web_acl.arn
}

# 어떤 룰에 걸렸는지 남겨야 4.3 알림과 5.2 증빙에 쓸 수 있음. 대상 로그 그룹은 3.2의 aws-waf-logs-cnb
resource "aws_wafv2_web_acl_logging_configuration" "web_acl" {
  count = var.log_group == null ? 0 : 1

  resource_arn            = aws_wafv2_web_acl.web_acl.arn
  log_destination_configs = [var.log_group.arn]
}
