// CloudWatch Logs KMS 암호화 누락
resource "aws_cloudwatch_log_group" "insecure_test" {
  name              = "/cnb/insecure-test"
  retention_in_days = 30
}