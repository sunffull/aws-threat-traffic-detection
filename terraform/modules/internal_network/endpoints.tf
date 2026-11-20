locals {
  s3_read_access_configured = length(var.s3_read_object_arns) > 0
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.internal.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.private_2a.id,
    aws_route_table.private_2c.id,
  ]

  # 승인 객체 미지정 시 기본 전체 허용 정책 대신 명시적 거부를 적용한다.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid = local.s3_read_access_configured ? (
          "AllowApprovedObjectReads"
        ) : "DenyAccessUntilConfigured"

        Effect    = local.s3_read_access_configured ? "Allow" : "Deny"
        Principal = "*"
        Action    = local.s3_read_access_configured ? ["s3:GetObject"] : ["s3:*"]
        Resource  = local.s3_read_access_configured ? var.s3_read_object_arns : ["*"]
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-internal-s3-endpoint"
  }
}
