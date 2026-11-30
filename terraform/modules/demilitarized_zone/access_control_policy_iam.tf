data "aws_partition" "current" {}

data "aws_iam_policy_document" "vpn_server_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    effect  = "Allow"

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "vpn_server" {
  name               = "dmz-vpn-server-role"
  description        = "VPN Session Manager access and CloudWatch agent permissions"
  assume_role_policy = data.aws_iam_policy_document.vpn_server_assume_role.json

  tags = {
    Name = "dmz-vpn-server-role"
  }
}

resource "aws_iam_role_policy_attachment" "vpn_server_cloudwatch" {
  role       = aws_iam_role.vpn_server.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# VPN 서버가 인바운드 SSH 없이 Session Manager에 연결할 수 있게 한다.
resource "aws_iam_role_policy_attachment" "vpn_server_ssm" {
  role       = aws_iam_role.vpn_server.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# 고객 관리형 키로 암호화된 로그 그룹에 쓸 때 CloudWatch Logs 경유로만 허용한다.
data "aws_iam_policy_document" "vpn_server_cloudwatch_kms" {
  statement {
    sid    = "WriteEncryptedVpnLogs"
    effect = "Allow"
    actions = [
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = [var.kms_key_arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["logs.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "vpn_server_cloudwatch_kms" {
  name   = "dmz-vpn-server-cloudwatch-kms"
  role   = aws_iam_role.vpn_server.name
  policy = data.aws_iam_policy_document.vpn_server_cloudwatch_kms.json
}

resource "aws_iam_instance_profile" "vpn_server" {
  name = "dmz-vpn-server-instance-profile"
  role = aws_iam_role.vpn_server.name

  # VPN 서버가 부팅할 때 Session Manager 연결과 로그 전송 권한이 연결되어 있도록 한다.
  depends_on = [
    aws_iam_role_policy_attachment.vpn_server_cloudwatch,
    aws_iam_role_policy_attachment.vpn_server_ssm,
    aws_iam_role_policy.vpn_server_cloudwatch_kms,
  ]

  tags = {
    Name = "dmz-vpn-server-instance-profile"
  }
}
