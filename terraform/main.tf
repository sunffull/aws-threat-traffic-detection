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

module "logging" {
  source = "./modules/logging"

  project_name = var.project_name
  aws_region   = var.aws_region
  kms_key_arn  = module.encryption.customer_managed_key.arn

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
  kms_key_arn  = module.encryption.customer_managed_key.arn

  log_groups = module.logging.log_groups
  monitoring = var.logging_monitoring
}
