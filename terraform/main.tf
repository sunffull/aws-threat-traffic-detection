module "demilitarized_zone" {
  source = "./modules/demilitarized_zone"

  aws_region = var.aws_region

  transit_gateway_id           = module.transit_gateway.routing_transit_gateway_id
  internal_vpc_cidr_block      = module.internal_network.vpc_cidr_block
  web_server_subnet_cidr_block = module.internal_network.web_server_subnet_cidr_block
  install_mode                 = var.install_mode

  vpn_certificate_bucket_name = "" # TODO: 인증서 보관 버킷명 적용 필요함.
  vpn_certificate_prefix      = "" # TODO: 버킷 내 인증서 경로 적용 필요함.
  kms_key_arn                 = aws_kms_key.customer_managed.arn
}

module "internal_network" {
  source = "./modules/internal_network"

  project_name = var.project_name
  aws_region   = var.aws_region

  transit_gateway_id = module.transit_gateway.routing_transit_gateway_id
  install_mode       = var.install_mode
  scenario7_route    = var.scenario7_route

  vpn_client_cidr_block     = module.demilitarized_zone.vpn_client_cidr_block
  kms_key_arn               = aws_kms_key.customer_managed.arn
  web_server_ssh_public_key = file("${path.root}/keys/cnb-web-server.pub")
  waf_log_group_arn         = module.logging.log_groups["web_application_firewall"].arn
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

  # 로그 이름·암호화·전달 권한은 logging 모듈의 설정을 재사용한다.
  log_groups = {
    alert_name = module.logging.log_groups["network_firewall_alert"].name
    flow_name  = module.logging.log_groups["network_firewall_flow"].name
  }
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

module "logging" {
  source = "./modules/logging"

  project_name = var.project_name
  aws_region   = var.aws_region
  kms_key_arn  = aws_kms_key.customer_managed.arn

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

module "vpc_endpoints" {
  source = "./modules/vpc_endpoints"

  project_name = var.project_name
  aws_region   = var.aws_region

  vpc_id              = module.internal_network.vpc_id
  route_table_ids     = module.internal_network.private_route_table_ids
  s3_read_object_arns = var.s3_read_object_arns
}
