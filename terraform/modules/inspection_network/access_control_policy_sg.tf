# 기본 보안 그룹의 허용 규칙을 제거한다.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.inspection.id

  ingress = []
  egress  = []

  tags = {
    Name = "inspection-default-security-group"
  }
}
