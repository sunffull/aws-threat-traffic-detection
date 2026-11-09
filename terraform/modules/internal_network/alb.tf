resource "aws_lb" "web_server_alb" {
  name               = "web-server-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [aws_security_group.web_server_alb.id]

  subnets = [
    aws_subnet.private_2a.id,
    aws_subnet.private_2c.id,
  ]

  drop_invalid_header_fields = true

  tags = {
    Name = "internal-web-server-alb"
  }
}

resource "aws_lb_target_group" "web_server_alb" {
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

resource "aws_security_group" "web_server_alb" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-web-server-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "web_server_alb_sg_ingress_http" {
  security_group_id = aws_security_group.web_server_alb.id

  cidr_ipv4   = var.vpn_client_cidr_block
  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  tags = {
    Name = "internal-web-server-alb-sg-ingress-http"
  }
}

resource "aws_vpc_security_group_egress_rule" "web_server_alb_sg_egress_http" {
  security_group_id = aws_security_group.web_server_alb.id

  referenced_security_group_id = aws_security_group.web_server.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80

  tags = {
    Name = "internal-web-server-alb-sg-egress-http"
  }
}
