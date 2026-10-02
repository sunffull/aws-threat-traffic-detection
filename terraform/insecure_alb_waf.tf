// ALB WAF 연결 누락 CI 검증
resource "aws_lb" "insecure_waf_test" {
  name               = "insecure-waf-test-alb"
  internal           = false
  load_balancer_type = "application"

  subnets = [
    "subnet-11111111",
    "subnet-22222222"
  ]
}