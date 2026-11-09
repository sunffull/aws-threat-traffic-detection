module "web_application_firewall" {
  source = "./modules/web_application_firewall"

  project_name = var.project_name

  # TODO: 3.1 ALB, 3.2 로깅 모듈 병합 후 연결
  # load_balancer = { arn = module.<3.1 모듈>.<ALB ARN> }
  # log_group     = { arn = module.logging.log_groups["web_application_firewall"].arn }
}
