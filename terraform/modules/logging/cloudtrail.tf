resource "aws_iam_role" "cloudtrail_logs" {
  name = "${var.project_name}-cloudtrail-logs-${var.aws_region}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "cloudtrail.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "cloudtrail_logs" {
  name = "publish-cloudtrail-logs"
  role = aws_iam_role.cloudtrail_logs.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.logs["cloudtrail"].arn}:log-stream:*"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Encrypt", "kms:GenerateDataKey*", "kms:Describe*"]
        Resource = var.kms_key_arn
        Condition = {
          StringEquals = { "kms:ViaService" = "logs.${var.aws_region}.${data.aws_partition.current.dns_suffix}" }
        }
      }
    ]
  })
}

resource "aws_cloudtrail" "audit" {
  #checkov:skip=CKV_AWS_252: WBS 3.2에서 S3 로그 파일 전달 SNS 알림은 구현 범위에서 제외

  name                          = local.cloudtrail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  kms_key_id                    = var.kms_key_arn
  enable_logging                = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  cloud_watch_logs_group_arn = "${aws_cloudwatch_log_group.logs["cloudtrail"].arn}:*"
  cloud_watch_logs_role_arn  = aws_iam_role.cloudtrail_logs.arn

  event_selector {
    include_management_events = true
    read_write_type           = "All"
  }

  # 첫 로그 전달 전에 S3 버킷 설정과 CloudWatch Logs 쓰기 정책 적용
  depends_on = [
    aws_s3_bucket_policy.cloudtrail,
    aws_s3_bucket_server_side_encryption_configuration.cloudtrail,
    aws_iam_role_policy.cloudtrail_logs,
  ]
}
