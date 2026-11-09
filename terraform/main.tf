module "demilitarized_zone" {
  source = "./modules/demilitarized_zone"

  aws_region = var.aws_region

  transit_gateway_id      = module.transit_gateway.routing_transit_gateway_id
  internal_vpc_cidr_block = module.internal_network.vpc_cidr_block
}

module "internal_network" {
  source = "./modules/internal_network"

  aws_region = var.aws_region

  transit_gateway_id = module.transit_gateway.routing_transit_gateway_id
  install_mode       = var.install_mode
  scenario7_route    = var.scenario7_route
}

module "inspection_network" {
  source = "./modules/inspection_network"

  aws_region = var.aws_region

  transit_gateway_id = module.transit_gateway.routing_transit_gateway_id
}

module "transit_gateway" {
  source = "./modules/transit_gateway"

  dmz_vpc_id             = module.demilitarized_zone.vpc_id
  dmz_transit_subnet_ids = module.demilitarized_zone.transit_subnet_ids

  internal_vpc_id             = module.internal_network.vpc_id
  internal_transit_subnet_ids = module.internal_network.transit_subnet_ids

  inspection_vpc_id             = module.inspection_network.vpc_id
  inspection_transit_subnet_ids = module.inspection_network.transit_subnet_ids
}

module "network_firewall" {
  source = "./modules/network_firewall"

  kms_key_arn = var.network_firewall_kms_key_arn

  project_name               = var.project_name
  vpc_id                     = module.inspection_network.vpc_id
  firewall_subnet_id         = module.inspection_network.firewall_subnet_id
  firewall_availability_zone = module.inspection_network.firewall_availability_zone
  transit_route_table_id     = module.inspection_network.transit_route_table_id

  internal_vpc_cidr_block = module.internal_network.vpc_cidr_block
  install_mode            = var.install_mode
  enable_detection_rules  = var.enable_firewall_detection_rules

  # PR #9 병합 후 실제 로그 그룹 출력을 아래 형태로 연결한다.
  # 로그 그룹 이름만 하드코딩하면 생성·권한 준비 여부가 보장되지 않는다.
  # log_groups = {
  #   alert_name = module.logging.log_groups["network_firewall_alert"].name
  #   flow_name  = module.logging.log_groups["network_firewall_flow"].name
  # }

  # PR #13 병합 후 기본 대역값 대신 다음 출력을 연결한다.
  # vpn_client_cidr_block        = module.demilitarized_zone.vpn_client_cidr_block
  # web_server_subnet_cidr_block = module.internal_network.web_server_subnet_cidr_block
}
