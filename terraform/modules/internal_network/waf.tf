locals {
  web_acl_name = "${var.project_name}-web-acl"

  login_rate_limit_rule_name = "login-rate-limit"
}

resource "aws_wafv2_web_acl" "web_acl" {
  name        = local.web_acl_name
  description = "Web request inspection in front of the internal ALB"
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 10

    override_action {
      dynamic "none" {
        for_each = var.waf_rule_action_mode == "BLOCK" ? [1] : []

        content {}
      }

      dynamic "count" {
        for_each = var.waf_rule_action_mode == "COUNT" ? [1] : []

        content {}
      }
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"
        version     = var.waf_managed_rule_group_versions.common_rule_set

        dynamic "rule_action_override" {
          for_each = toset(var.waf_false_positive_rule_overrides.common_rule_set)

          content {
            name = rule_action_override.value

            action_to_use {
              count {}
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "AWSManagedRulesSQLiRuleSet"
    priority = 20

    override_action {
      dynamic "none" {
        for_each = var.waf_rule_action_mode == "BLOCK" ? [1] : []

        content {}
      }

      dynamic "count" {
        for_each = var.waf_rule_action_mode == "COUNT" ? [1] : []

        content {}
      }
    }

    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesSQLiRuleSet"
        version     = var.waf_managed_rule_group_versions.sql_database

        dynamic "rule_action_override" {
          for_each = toset(var.waf_false_positive_rule_overrides.sql_database)

          content {
            name = rule_action_override.value

            action_to_use {
              count {}
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesSQLiRuleSet"
      sampled_requests_enabled   = true
    }
  }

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
        version     = var.waf_managed_rule_group_versions.known_bad_inputs
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "AWSManagedRulesKnownBadInputsRuleSet"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = local.login_rate_limit_rule_name
    priority = 40

    action {
      dynamic "block" {
        for_each = var.waf_rule_action_mode == "BLOCK" ? [1] : []

        content {}
      }

      dynamic "count" {
        for_each = var.waf_rule_action_mode == "COUNT" ? [1] : []

        content {}
      }
    }

    statement {
      rate_based_statement {
        limit                 = var.waf_login_rate_limit.limit
        evaluation_window_sec = var.waf_login_rate_limit.evaluation_window_sec
        aggregate_key_type    = "IP"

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
                search_string         = var.waf_login_rate_limit.uri_path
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

resource "aws_wafv2_web_acl_association" "load_balancer" {
  count = var.enable_web_acl_association ? 1 : 0

  resource_arn = aws_lb.web_server_alb.arn
  web_acl_arn  = aws_wafv2_web_acl.web_acl.arn
}

resource "aws_wafv2_web_acl_logging_configuration" "web_acl" {
  resource_arn            = aws_wafv2_web_acl.web_acl.arn
  log_destination_configs = [var.waf_log_group_arn]
}
