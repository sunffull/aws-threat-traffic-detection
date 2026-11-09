resource "aws_security_group" "alb_sg" {
  vpc_id = aws_vpc.internal.id

  tags = {
    Name = "internal-alb-sg"
  }
}
