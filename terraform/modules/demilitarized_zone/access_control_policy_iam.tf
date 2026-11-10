data "aws_partition" "current" {}

locals {
  vpn_certificate_bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${var.vpn_certificate_bucket_name}"
}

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
  description        = "VPN certificate access and CloudWatch agent permissions"
  assume_role_policy = data.aws_iam_policy_document.vpn_server_assume_role.json

  tags = {
    Name = "dmz-vpn-server-role"
  }
}

# TODO: 인증서 버킷에 적용할 KMS 키의 복호화 권한을 연결한다.
data "aws_iam_policy_document" "vpn_server_certificates" {
  statement {
    sid       = "ReadVpnCertificates"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${local.vpn_certificate_bucket_arn}/${var.vpn_certificate_prefix}/*"]
  }

  statement {
    sid       = "ListVpnCertificates"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [local.vpn_certificate_bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${var.vpn_certificate_prefix}/*"]
    }
  }
}

resource "aws_iam_role_policy" "vpn_server_certificates" {
  count = var.vpn_certificate_bucket_name == "" ? 0 : 1 # TODO: 인증서 보관 버킷 생성 및 적용 후 조건식 제거

  name   = "dmz-vpn-server-certificates-read"
  role   = aws_iam_role.vpn_server.name
  policy = data.aws_iam_policy_document.vpn_server_certificates.json
}

resource "aws_iam_role_policy_attachment" "vpn_server_cloudwatch" {
  role       = aws_iam_role.vpn_server.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "vpn_server" {
  name = "dmz-vpn-server-instance-profile"
  role = aws_iam_role.vpn_server.name

  # VPN 서버가 부팅할 때 인증서 다운로드와 로그 전송 권한이 연결되어 있도록 한다.
  depends_on = [
    aws_iam_role_policy.vpn_server_certificates,
    aws_iam_role_policy_attachment.vpn_server_cloudwatch,
  ]

  tags = {
    Name = "dmz-vpn-server-instance-profile"
  }
}
