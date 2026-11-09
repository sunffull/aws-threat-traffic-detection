module "encryption" {
  source = "./modules/encryption"

  project_name = var.project_name
  aws_region   = var.aws_region
}
