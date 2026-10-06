module "demilitarized_zone" {
  source = "./modules/demilitarized_zone"
}

module "internal_network" {
  source = "./modules/internal_network"
}

module "inspection_network" {
  source = "./modules/inspection_network"
}

module "transit_gateway" {
  source = "./modules/transit_gateway"

  dmz_vpc_id             = module.demilitarized_zone.vpc_id
  dmz_transit_subnet_ids = module.demilitarized_zone.transit_subnet_ids

  internal_vpc_id             = module.internal_network.vpc_id
  internal_transit_subnet_ids = module.internal_network.transit_gateway_subnet_ids

  inspection_vpc_id             = module.inspection_network.vpc_id
  inspection_transit_subnet_ids = module.inspection_network.transit_gateway_subnet_ids
}
