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
