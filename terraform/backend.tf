terraform {
  backend "s3" {
    bucket       = "cnb-terraform-state-e84fa8"
    key          = "cnb/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
