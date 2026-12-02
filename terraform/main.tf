module "demilitarized_zone" {
  source = "./modules/demilitarized_zone"

  aws_region = var.aws_region

  transit_gateway_id           = module.transit_gateway.routing_transit_gateway_id
  internal_vpc_cidr_block      = module.internal_network.vpc_cidr_block
  web_server_subnet_cidr_block = module.internal_network.web_server_subnet_cidr_block
  install_mode                 = var.install_mode

  kms_key_arn = aws_kms_key.customer_managed.arn
}

module "internal_network" {
  source = "./modules/internal_network"

  project_name = var.project_name
  aws_region   = var.aws_region

  transit_gateway_id = module.transit_gateway.routing_transit_gateway_id
  install_mode       = var.install_mode
  scenario7_route    = var.scenario7_route
  web_server_ami_id  = var.web_server_ami_id

  vpn_client_cidr_block     = module.demilitarized_zone.vpn_client_cidr_block
  kms_key_arn               = aws_kms_key.customer_managed.arn
  web_server_ssh_public_key = file("${path.root}/keys/cnb-web-server.pub")
  waf_log_group_arn         = module.logging.log_groups["web_application_firewall"].arn

  enable_web_acl_association = var.enable_web_acl_association
  waf_rule_action_mode       = var.waf_rule_action_mode

  waf_false_positive_rule_overrides = var.waf_false_positive_rule_overrides

  # TODO(4.5): 시나리오 5의 승인 버킷·객체 확정 후 해당 객체 ARN을 입력한다.
  s3_read_object_arns = var.s3_read_object_arns
}

module "inspection_network" {
  source = "./modules/inspection_network"

  project_name = var.project_name
  aws_region   = var.aws_region
  kms_key_arn  = aws_kms_key.customer_managed.arn

  transit_gateway_id = module.transit_gateway.routing_transit_gateway_id
  install_mode       = var.install_mode

  vpn_client_cidr_block        = module.demilitarized_zone.vpn_client_cidr_block
  internal_vpc_cidr_block      = module.internal_network.vpc_cidr_block
  web_server_subnet_cidr_block = module.internal_network.web_server_subnet_cidr_block
  enable_detection_rules       = var.enable_firewall_detection_rules
}

module "transit_gateway" {
  source = "./modules/transit_gateway"

  dmz_vpc_id             = module.demilitarized_zone.vpc_id
  dmz_transit_subnet_ids = module.demilitarized_zone.transit_subnet_ids
  vpn_client_cidr_block  = module.demilitarized_zone.vpn_client_cidr_block

  internal_vpc_id             = module.internal_network.vpc_id
  internal_transit_subnet_ids = module.internal_network.transit_subnet_ids

  inspection_vpc_id             = module.inspection_network.vpc_id
  inspection_transit_subnet_ids = module.inspection_network.transit_subnet_ids
}
module "detection" {
  source = "./modules/detection"

  project_name            = var.project_name
  aws_region              = var.aws_region
  enable_guardduty        = var.enable_guardduty       # TODO: 가드듀티 활성화 - true
  enable_access_analyzer  = var.enable_access_analyzer # TODO: IAM Access Analyzer 활성화 - true
  enable_securityhub      = var.enable_securityhub     # TODO: AWS Config와 Security Hub CSPM 활성화 - true
  notification_lambda_arn = module.alerting.lambda_arn
  config_log_bucket_name  = module.logging.config_delivery_destination.s3_bucket_name
  config_log_prefix       = module.logging.config_delivery_destination.s3_key_prefix
  config_log_kms_key_arn  = aws_kms_key.customer_managed.arn
}

module "logging" {
  source = "./modules/logging"

  project_name = var.project_name
  aws_region   = var.aws_region
  kms_key_arn  = aws_kms_key.customer_managed.arn

  network_firewall_arn = module.inspection_network.network_firewall_arn

  vpc_ids = {
    dmz        = module.demilitarized_zone.vpc_id
    internal   = module.internal_network.vpc_id
    inspection = module.inspection_network.vpc_id
  }
}

module "security_monitoring" {
  source = "./modules/security_monitoring"

  project_name = var.project_name
  aws_region   = var.aws_region
  kms_key_arn  = aws_kms_key.customer_managed.arn

  log_groups = module.logging.log_groups
  monitoring = var.logging_monitoring
}

module "alerting" {
  source = "./modules/alerting"

  enable_security_notifications          = var.enable_security_notifications
  slack_webhook_parameter_name           = var.slack_webhook_parameter_name
  enable_notification_alarm_subscription = var.enable_notification_alarm_subscription
  project_name                           = var.project_name
  aws_region                             = var.aws_region
  kms_key_arn                            = aws_kms_key.customer_managed.arn
  security_alarm_topic_arn               = module.security_monitoring.security_alarm_topic_arn
  alarm_log_groups                       = module.security_monitoring.alarm_log_groups
  log_groups                             = module.logging.log_groups
}
