terraform {
  backend "s3" {
    bucket       = "your-terraform-state-bucket"
    key          = "cnb/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
