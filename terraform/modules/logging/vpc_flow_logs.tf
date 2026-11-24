resource "aws_iam_role" "vpc_flow_logs" {
  name = "${var.project_name}-vpc-flow-logs-${var.aws_region}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account_id }
        # Flow Log 생성 전에 ID를 알 수 없어 계정과 리전까지 제한
        ArnLike = { "aws:SourceArn" = "arn:${local.partition}:ec2:${var.aws_region}:${local.account_id}:vpc-flow-log/*" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "vpc_flow_logs" {
  name = "publish-vpc-flow-logs"
  role = aws_iam_role.vpc_flow_logs.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "logs:DescribeLogGroups"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:DescribeLogStreams"]
        Resource = aws_cloudwatch_log_group.logs["vpc_flow"].arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.logs["vpc_flow"].arn}:log-stream:*"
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

resource "aws_flow_log" "vpc" {
  for_each = var.vpc_ids

  vpc_id                   = each.value
  iam_role_arn             = aws_iam_role.vpc_flow_logs.arn
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.logs["vpc_flow"].arn
  traffic_type             = "ALL"
  max_aggregation_interval = 60

  tags = {
    Name = "${var.project_name}-${each.key}-flow-log"
  }

  # Flow Log 생성 전에 역할의 CloudWatch 쓰기 정책 적용
  depends_on = [aws_iam_role_policy.vpc_flow_logs]
}
