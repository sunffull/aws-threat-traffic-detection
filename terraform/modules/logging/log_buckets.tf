data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  # 계정·리전별 배포 시 S3 버킷 이름 충돌 가능성 감소
  bucket_name_prefix = "${var.project_name}-${data.aws_caller_identity.current.account_id}-${var.aws_region}"

  # 액세스 로그 저장 요청이 다시 기록되는 루프를 피하기 위해 수신 버킷 분리
  log_bucket_names = {
    cloudtrail    = "${local.bucket_name_prefix}-cloudtrail"
    server_access = "${local.bucket_name_prefix}-s3-access-logs"
  }

  server_access_log_prefix = "cloudtrail-bucket/"
}

locals {
  account_id        = data.aws_caller_identity.current.account_id
  partition         = data.aws_partition.current.partition
  cloudtrail_name   = "${var.project_name}-cloudtrail"
  config_key_prefix = "config"

  # Trail 생성 전에 버킷 정책을 적용할 수 있도록 이름으로 ARN 구성
  cloudtrail_arn = "arn:${local.partition}:cloudtrail:${var.aws_region}:${local.account_id}:trail/${local.cloudtrail_name}"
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

# CloudTrail 로그 파일과 별개인 S3 버킷 접근 기록의 전송 권한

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

  # 액세스 로깅 활성화 전 S3 로그 전송 서비스에 수신 버킷 쓰기 권한 부여
  depends_on = [aws_s3_bucket_policy.server_access_logs]
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.logs["cloudtrail"].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudTrailBucketAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.logs["cloudtrail"].arn
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        Sid       = "AllowCloudTrailLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs["cloudtrail"].arn}/AWSLogs/${local.account_id}/*"
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.cloudtrail_arn
            "s3:x-amz-acl"  = "bucket-owner-full-control"
          }
        }
      },
      {
        Sid       = "AllowConfigBucketChecks"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = ["s3:GetBucketAcl", "s3:ListBucket"]
        Resource  = aws_s3_bucket.logs["cloudtrail"].arn
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
        }
      },
      {
        Sid       = "AllowConfigLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs["cloudtrail"].arn}/${local.config_key_prefix}/AWSLogs/${local.account_id}/Config/*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = local.account_id
            "s3:x-amz-acl"      = "bucket-owner-full-control"
          }
        }
      }
    ]
  })
}
