data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
}

# 제19조②: AWS 관리형 키는 정책 변경·수동 교체·삭제 예약이 불가해 고객 관리형 키 1개로 주입·운용·갱신·폐기 절차를 구현
resource "aws_kms_key" "customer_managed" {
  description             = "${var.project_name} S등급 데이터(state·로그·EBS) 암호화용 고객 관리형 키"
  enable_key_rotation     = true
  rotation_period_in_days = var.key_rotation_period_in_days
  deletion_window_in_days = var.key_deletion_window_in_days

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # 계정 IAM 정책으로 사람(1.0 인프라 관리 그룹)과 실행 역할(4.3 Lambda)에 키 사용 권한 위임
        Sid       = "AllowAccountIamPolicies"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${local.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        # 서비스는 IAM 위임만으로 키를 쓰지 못해 로그 그룹 암호화 주체를 키 정책에 명시
        Sid       = "AllowCloudWatchLogsEncryption"
        Effect    = "Allow"
        Principal = { Service = "logs.${var.aws_region}.amazonaws.com" }
        Action = [
          "kms:Encrypt*",
          "kms:Decrypt*",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*"
        ]
        Resource = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:${local.partition}:logs:${var.aws_region}:${local.account_id}:log-group:*"
          }
        }
      },
      {
        Sid       = "AllowCloudTrailEncryption"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:GenerateDataKey*"
        Resource  = "*"
        Condition = {
          StringLike = {
            "kms:EncryptionContext:aws:cloudtrail:arn" = "arn:${local.partition}:cloudtrail:*:${local.account_id}:trail/*"
          }
          StringEquals = { "aws:SourceAccount" = local.account_id }
        }
      },
      {
        Sid       = "AllowCloudTrailDescribeKey"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
        }
      }
    ]
  })
}

resource "aws_kms_alias" "customer_managed" {
  name          = "alias/${var.project_name}-customer-managed"
  target_key_id = aws_kms_key.customer_managed.key_id
}

# 3.1 EC2 코드에서 kms_key_id를 빠뜨려도 이 리전의 새 EBS 볼륨이 고객 관리형 키로 암호화되도록 계정 기본값 지정
resource "aws_ebs_encryption_by_default" "ebs" {
  enabled = true
}

resource "aws_ebs_default_kms_key" "ebs" {
  key_arn = aws_kms_key.customer_managed.arn
}
