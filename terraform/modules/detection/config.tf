# 3.7 CSPM 점검 입력. 저장 버킷·KMS 키는 3.2/3.3에서 연결.
# 제18조 관련 설정 기록. 기존 버킷 정책과 KMS 키 정책을 덮어쓰지 않음.
resource "aws_iam_role" "config_recorder" {
  count = var.enable_securityhub ? 1 : 0
  name  = "${var.project_name}-config-recorder"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "AWS:SourceAccount" = data.aws_caller_identity.detection_account[0].account_id }
        ArnLike      = { "AWS:SourceArn" = "arn:${data.aws_partition.current.partition}:config:${var.aws_region}:${data.aws_caller_identity.detection_account[0].account_id}:*" }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config_resource_read" {
  count      = var.enable_securityhub ? 1 : 0
  role       = aws_iam_role.config_recorder[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_iam_role_policy" "config_delivery" {
  count = var.enable_securityhub ? 1 : 0
  name  = "${var.project_name}-config-delivery"
  role  = aws_iam_role.config_recorder[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "CheckDeliveryBucket"
        Effect   = "Allow"
        Action   = ["s3:GetBucketAcl"]
        Resource = "arn:${data.aws_partition.current.partition}:s3:::${var.config_log_bucket_name}"
      },
      {
        Sid       = "WriteConfigPrefixOnly"
        Effect    = "Allow"
        Action    = ["s3:PutObject", "s3:PutObjectAcl"]
        Resource  = "arn:${data.aws_partition.current.partition}:s3:::${var.config_log_bucket_name}/${trim(var.config_log_prefix, "/")}/AWSLogs/${data.aws_caller_identity.detection_account[0].account_id}/Config/*"
        Condition = { StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" } }
      },
      {
        Sid      = "EncryptConfigRecords"
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = var.config_log_kms_key_arn
      }
    ]
  })
}

resource "aws_config_configuration_recorder" "resource_configuration" {
  count    = var.enable_securityhub ? 1 : 0
  name     = "${var.project_name}-configuration-recorder"
  role_arn = aws_iam_role.config_recorder[0].arn
  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
  depends_on = [aws_iam_role_policy_attachment.config_resource_read, aws_iam_role_policy.config_delivery]
}

resource "aws_config_delivery_channel" "configuration_records" {
  count          = var.enable_securityhub ? 1 : 0
  name           = "${var.project_name}-config-delivery"
  s3_bucket_name = var.config_log_bucket_name
  s3_key_prefix  = trim(var.config_log_prefix, "/")
  s3_kms_key_arn = var.config_log_kms_key_arn
  depends_on     = [aws_config_configuration_recorder.resource_configuration, aws_iam_role_policy.config_delivery]
}

resource "aws_config_configuration_recorder_status" "resource_recording" {
  count      = var.enable_securityhub ? 1 : 0
  name       = aws_config_configuration_recorder.resource_configuration[0].name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.configuration_records]
}
