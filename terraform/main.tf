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
