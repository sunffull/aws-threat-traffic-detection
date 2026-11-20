data "aws_acm_certificate" "web_server_alb" {
  domain      = "*.${var.aws_region}.elb.amazonaws.com"
  types       = ["IMPORTED"]
  most_recent = true
}

resource "aws_lb" "web_server_alb" {
  #checkov:skip=CKV_AWS_91: ALB 접근 로그는 아티팩트상 정의된 사항이 아니고, 해소 필요할 경우 추가적인 공수 소요로 인해 예외 처리

  name               = "web-server-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.web_server_alb.id]

  subnets = [
    aws_subnet.private_2a.id,
    aws_subnet.private_2c.id,
  ]

  drop_invalid_header_fields = true
  enable_deletion_protection = true

  tags = {
    Name = "internal-web-server-alb"
  }
}

resource "aws_lb_target_group" "web_server_alb" {
  name        = "web-server-alb-target-group"
  vpc_id      = aws_vpc.internal.id
  target_type = "instance"
  protocol    = "HTTPS"
  port        = 443

  health_check {
    protocol = "HTTPS"
    port     = "traffic-port"
    path     = "/health.html"
    matcher  = "200"
  }

  tags = {
    Name = "internal-web-server-alb-target-group"
  }
}

resource "aws_lb_target_group_attachment" "web_server_alb" {
  target_group_arn = aws_lb_target_group.web_server_alb.arn
  target_id        = aws_instance.web_server.id
  port             = 443
}

resource "aws_lb_listener" "web_server_alb_http_listener" {
  load_balancer_arn = aws_lb.web_server_alb.arn
  protocol          = "HTTP"
  port              = 80

  default_action {
    type = "redirect"

    redirect {
      protocol    = "HTTPS"
      port        = "443"
      status_code = "HTTP_301"
    }
  }

  tags = {
    Name = "internal-web-server-alb-http-listener"
  }
}

resource "aws_lb_listener" "web_server_alb_https_listener" {
  load_balancer_arn = aws_lb.web_server_alb.arn
  protocol          = "HTTPS"
  port              = 443
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = data.aws_acm_certificate.web_server_alb.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web_server_alb.arn
  }

  tags = {
    Name = "internal-web-server-alb-https-listener"
  }
}
