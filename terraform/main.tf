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

module "encryption" {
  source = "./modules/encryption"

  project_name = var.project_name
  aws_region   = var.aws_region

  # 3.2 logging 모듈의 Trail 이름 규칙과 같아야 함
  cloudtrail_name = "${var.project_name}-cloudtrail"

  # Infra-admin 그룹(해찬·승민). 그룹 구성이 바뀌면 이 목록도 PR로 함께 바꿈
  key_administrator_iam_user_names = ["hckim", "smdo"]
  key_user_iam_user_names          = ["hckim", "smdo"]
}

module "web_application_firewall" {
  source = "./modules/web_application_firewall"

  project_name = var.project_name

  # TODO: 3.1 ALB, 3.2 로깅 모듈 병합 후 연결
  # load_balancer = { arn = module.<3.1 모듈>.<ALB ARN> }
  # log_group     = { arn = module.logging.log_groups["web_application_firewall"].arn }
}
