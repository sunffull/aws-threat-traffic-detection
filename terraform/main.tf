module "encryption" {
  source = "./modules/encryption"

  project_name = var.project_name
  aws_region   = var.aws_region

  # 3.2 logging 모듈의 Trail 이름 규칙과 같아야 함
  cloudtrail_name = "${var.project_name}-cloudtrail"

  key_administrator_arns = var.kms_key_administrator_arns
  key_user_arns          = var.kms_key_user_arns
}
