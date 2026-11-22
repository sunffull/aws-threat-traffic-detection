resource "aws_lb" "web_server_alb" {
  #checkov:skip=CKV2_AWS_20: WBS A7의 HTTP 시연 방침에 따라 HTTPS 리디렉션 미사용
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
  #checkov:skip=CKV_AWS_378: WBS 설계에 따라 ALB에서 웹서버로 HTTP 80 통신 유지

  name        = "web-server-alb-target-group"
  vpc_id      = aws_vpc.internal.id
  target_type = "instance"
  protocol    = "HTTP"
  port        = 80

  # TODO(4.0): 웹서버가 정적 페이지를 HTTP 200으로 제공하도록 구성해야한다.
  health_check {
    protocol = "HTTP"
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
  port             = 80
}

resource "aws_lb_listener" "web_server_alb_http_listener" {
  #checkov:skip=CKV_AWS_2: WBS A7의 HTTP 시연 방침에 따라 HTTP 리스너 유지
  #checkov:skip=CKV_AWS_103: WBS A7에서 TLS를 시연 범위에서 제외하여 TLS 정책 미설정

  load_balancer_arn = aws_lb.web_server_alb.arn
  protocol          = "HTTP"
  port              = 80

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web_server_alb.arn
  }

  tags = {
    Name = "internal-web-server-alb-http-listener"
  }
}
