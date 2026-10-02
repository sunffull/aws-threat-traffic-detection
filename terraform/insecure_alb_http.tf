// ALB HTTP Listener CI 검증
resource "aws_lb" "insecure_http_test" {
  name               = "insecure-http-test-alb"
  internal           = false
  load_balancer_type = "application"

  subnets = [
    "subnet-11111111",
    "subnet-22222222"
  ]
}

resource "aws_lb_listener" "insecure_http_test" {
  load_balancer_arn = aws_lb.insecure_http_test.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "test"
      status_code  = "200"
    }
  }
}