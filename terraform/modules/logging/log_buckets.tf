locals {
  # 계정·리전별 배포 시 S3 버킷 이름 충돌 가능성 감소
  bucket_name_prefix = "${var.project_name}-${local.account_id}-${var.aws_region}"

  server_access_log_prefix = "cloudtrail-bucket/"

  cloudtrail_name   = "${var.project_name}-cloudtrail"
  config_key_prefix = "config"

  # Trail 생성 전에 버킷 정책을 적용할 수 있도록 이름으로 ARN 구성
  cloudtrail_arn = "arn:${local.partition}:cloudtrail:${var.aws_region}:${local.account_id}:trail/${local.cloudtrail_name}"
}

resource "aws_s3_bucket" "cloudtrail" {
  #checkov:skip=CKV2_AWS_61: 최종 보고서 작성 후 두 로그 버킷을 수동으로 정리하므로 자동 만료 규칙 미사용
  #checkov:skip=CKV2_AWS_62: 두 S3 버킷은 로그 보관용이며 객체 생성·삭제 이벤트를 처리하는 후속 작업이 없어 이벤트 알림 미사용
  #checkov:skip=CKV_AWS_144: WBS 3.2에서 교차 리전 복제를 요구하지 않으며 단일 리전 로그 보관으로 시연 범위를 제한

  bucket = "${local.bucket_name_prefix}-cloudtrail"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }

    bucket_key_enabled = true
  }
}

# 액세스 로그 저장 요청이 다시 기록되는 루프를 피하기 위해 수신 버킷 분리
resource "aws_s3_bucket" "server_access" {
  #checkov:skip=CKV2_AWS_61: 최종 보고서 작성 후 두 로그 버킷을 수동으로 정리하므로 자동 만료 규칙 미사용
  #checkov:skip=CKV2_AWS_62: 두 S3 버킷은 로그 보관용이며 객체 생성·삭제 이벤트를 처리하는 후속 작업이 없어 이벤트 알림 미사용
  #checkov:skip=CKV_AWS_145: S3 서버 액세스 로그 수신 버킷의 전달 요건에 따라 SSE-S3 사용
  #checkov:skip=CKV_AWS_144: WBS 3.2에서 교차 리전 복제를 요구하지 않으며 단일 리전 로그 보관으로 시연 범위를 제한

  bucket = "${local.bucket_name_prefix}-s3-access-logs"
}

resource "aws_s3_bucket_public_access_block" "cloudtrail" {
  bucket                  = aws_s3_bucket.cloudtrail.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "server_access" {
  bucket                  = aws_s3_bucket.server_access.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "server_access" {
  bucket = aws_s3_bucket.server_access.id

  versioning_configuration {
    status = "Enabled"
  }
}

# CloudTrail 로그 파일과 별개인 S3 버킷 접근 기록의 전송 권한

resource "aws_s3_bucket_policy" "server_access_logs" {
  bucket = aws_s3_bucket.server_access.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowCloudTrailBucketAccessLogDelivery"
      Effect    = "Allow"
      Principal = { Service = "logging.s3.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.server_access.arn}/${local.server_access_log_prefix}*"
      Condition = {
        ArnLike      = { "aws:SourceArn" = aws_s3_bucket.cloudtrail.arn }
        StringEquals = { "aws:SourceAccount" = local.account_id }
      }
    }]
  })
}

resource "aws_s3_bucket_logging" "cloudtrail" {
  bucket        = aws_s3_bucket.cloudtrail.id
  target_bucket = aws_s3_bucket.server_access.id
  target_prefix = local.server_access_log_prefix

  # 액세스 로깅 활성화 전 S3 로그 전송 서비스에 수신 버킷 쓰기 권한 부여
  depends_on = [aws_s3_bucket_policy.server_access_logs]
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudTrailBucketAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.cloudtrail.arn
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        Sid       = "AllowCloudTrailLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.cloudtrail.arn}/AWSLogs/${local.account_id}/*"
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
        Resource  = aws_s3_bucket.cloudtrail.arn
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
        }
      },
      {
        Sid       = "AllowConfigLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.cloudtrail.arn}/${local.config_key_prefix}/AWSLogs/${local.account_id}/Config/*"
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
