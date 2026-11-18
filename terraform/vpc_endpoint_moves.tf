moved {
  from = module.vpc_endpoints.aws_vpc_endpoint.s3
  to   = module.internal_network.aws_vpc_endpoint.s3
}
