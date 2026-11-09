data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  # Trail 생성 전에 키 정책을 적용해야 하므로 이름으로 ARN 구성
  cloudtrail_arn = "arn:${local.partition}:cloudtrail:${var.aws_region}:${local.account_id}:trail/${var.cloudtrail_name}"

  # IAM 그룹은 키 정책 주체가 될 수 없어 사용자 ARN으로 지정. 사용자 이름만 코드에 두고 계정 ID는 조회값 사용
  key_administrator_arns = [for name in var.key_administrator_iam_user_names : "arn:${local.partition}:iam::${local.account_id}:user/${name}"]
  key_user_arns          = [for name in var.key_user_iam_user_names : "arn:${local.partition}:iam::${local.account_id}:user/${name}"]

  # 금융보안원 안내서 4.3: 키 관리 동작. AWS 콘솔 기본 키 정책의 관리자 동작과 같음
  key_administration_actions = [
    "kms:Create*",
    "kms:Describe*",
    "kms:Enable*",
    "kms:List*",
    "kms:Put*",
    "kms:Update*",
    "kms:Revoke*",
    "kms:Disable*",
    "kms:Get*",
    "kms:Delete*",
    "kms:TagResource",
    "kms:UntagResource",
    "kms:ScheduleKeyDeletion",
    "kms:CancelKeyDeletion",
    "kms:RotateKeyOnDemand"
  ]

  # 조회(Describe·Get·List)는 plan에 필요하므로 막지 않고, 키 상태·정책을 바꾸는 동작만 관리자 외 차단
  key_modification_actions = [
    "kms:PutKeyPolicy",
    "kms:ScheduleKeyDeletion",
    "kms:CancelKeyDeletion",
    "kms:DisableKey",
    "kms:EnableKey",
    "kms:DisableKeyRotation",
    "kms:EnableKeyRotation",
    "kms:RotateKeyOnDemand",
    "kms:UpdateKeyDescription",
    "kms:CreateAlias",
    "kms:UpdateAlias",
    "kms:DeleteAlias",
    "kms:TagResource",
    "kms:UntagResource"
  ]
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
        # AWS 권장: aws:SourceAccount보다 aws:SourceArn으로 우리 Trail 하나만 허용
        Sid       = "AllowCloudTrailEncryption"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:GenerateDataKey*"
        Resource  = "*"
        Condition = {
          StringLike = {
            "kms:EncryptionContext:aws:cloudtrail:arn" = "arn:${local.partition}:cloudtrail:*:${local.account_id}:trail/*"
          }
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        # 버킷 키를 켠 SSE-KMS 버킷에 Trail을 만들거나 수정할 때 필요
        Sid       = "AllowCloudTrailDecrypt"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:Decrypt"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        Sid       = "AllowCloudTrailDescribeKey"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceArn" = local.cloudtrail_arn }
        }
      },
      {
        # 3.2 차단 알람이 고객 관리형 키로 암호화한 SNS 토픽에 게시할 수 있도록 허용
        Sid       = "AllowCloudWatchAlarmsPublishToEncryptedTopic"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = ["kms:GenerateDataKey*", "kms:Decrypt"]
        Resource  = "*"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account_id }
          ArnLike      = { "aws:SourceArn" = "arn:${local.partition}:cloudwatch:${var.aws_region}:${local.account_id}:alarm:*" }
        }
      },
      {
        # 안내서 4.3 최소인원: 계정 위임(kms:*) 때문에 PowerUserAccess를 가진 다른 그룹도 키를 바꿀 수 있어 명시적으로 거부
        Sid       = "DenyKeyModificationExceptAdministrators"
        Effect    = "Deny"
        Principal = { AWS = "*" }
        Action    = local.key_modification_actions
        Resource  = "*"
        Condition = {
          ArnNotEquals = {
            "aws:PrincipalArn" = concat(local.key_administrator_arns, ["arn:${local.partition}:iam::${local.account_id}:root"])
          }
        }
      },
      {
        Sid       = "AllowKeyAdministrators"
        Effect    = "Allow"
        Principal = { AWS = local.key_administrator_arns }
        Action    = local.key_administration_actions
        Resource  = "*"
      },
      {
        # 안내서 4.4: 목적에 맞는 암호화·복호화 동작만 허용
        Sid       = "AllowKeyUsers"
        Effect    = "Allow"
        Principal = { AWS = local.key_user_arns }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },
      {
        # EBS 볼륨 연결처럼 AWS 서비스가 사용자 대신 키를 쓰는 grant만 허용
        Sid       = "AllowKeyUsersAttachPersistentResources"
        Effect    = "Allow"
        Principal = { AWS = local.key_user_arns }
        Action    = ["kms:CreateGrant", "kms:ListGrants", "kms:RevokeGrant"]
        Resource  = "*"
        Condition = { Bool = { "kms:GrantIsForAWSResource" = true } }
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
