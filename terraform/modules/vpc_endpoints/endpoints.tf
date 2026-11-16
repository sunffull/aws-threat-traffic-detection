locals {
  # 승인 객체가 아직 정해지지 않아도 네트워크 구성의 plan은 가능하게 한다.
  # 실제 객체 읽기는 승인 목록이 연결된 뒤에만 허용한다.
  s3_read_access_configured = length(var.s3_read_object_arns) > 0
}

# WBS 3.4: 내부망에 인터넷 기본 경로를 추가하지 않고 S3 접근 경로를 구성한다.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  # Gateway 엔드포인트는 서브넷이 아니라 라우팅 테이블에 연결한다.
  # 내부망의 Private 2a·2c 라우팅 테이블을 함께 전달받는다.
  route_table_ids = var.route_table_ids

  # 정책을 생략하면 기본 전체 허용이 적용되므로 항상 명시한다.
  # 승인 목록이 비어 있으면 전체 거부, 연결되면 지정된 객체 읽기만 허용한다.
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
