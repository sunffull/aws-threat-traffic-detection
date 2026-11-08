data "aws_caller_identity" "current" {}

locals {
  # 계정/리전별 배포 시 버킷 이름 충돌 방지
  bucket_name_prefix = "${var.project_name}-${data.aws_caller_identity.current.account_id}-${var.aws_region}"

  # 액세스 로그 쓰기 요청이 다시 로깅되는 루프를 막기 위해 수신 버킷 분리
  log_bucket_names = {
    cloudtrail    = "${local.bucket_name_prefix}-cloudtrail"
    server_access = "${local.bucket_name_prefix}-s3-access-logs"
  }

  server_access_log_prefix = "cloudtrail-bucket/"
}

resource "aws_s3_bucket" "logs" {
  for_each = local.log_bucket_names

  bucket = each.value
}

resource "aws_s3_bucket_public_access_block" "logs" {
  for_each = aws_s3_bucket.logs

  bucket                  = each.value.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_policy" "server_access_logs" {
  bucket = aws_s3_bucket.logs["server_access"].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowCloudTrailBucketAccessLogDelivery"
      Effect    = "Allow"
      Principal = { Service = "logging.s3.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.logs["server_access"].arn}/${local.server_access_log_prefix}*"
      Condition = {
        ArnLike      = { "aws:SourceArn" = aws_s3_bucket.logs["cloudtrail"].arn }
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

resource "aws_s3_bucket_logging" "cloudtrail" {
  bucket        = aws_s3_bucket.logs["cloudtrail"].id
  target_bucket = aws_s3_bucket.logs["server_access"].id
  target_prefix = local.server_access_log_prefix

  # 액세스 로깅 활성화 전에 수신 버킷의 로그 전송 권한 필요
  depends_on = [aws_s3_bucket_policy.server_access_logs]
}
