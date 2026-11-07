output "cloudtrail_bucket" {
  description = "CloudTrail 로그 저장 버킷의 ID와 ARN"
  value = {
    id  = aws_s3_bucket.logs["cloudtrail"].id
    arn = aws_s3_bucket.logs["cloudtrail"].arn
  }
}

output "log_groups" {
  description = "로그 유형별 CloudWatch Logs 로그 그룹 이름과 ARN"
  value = {
    for log_type, log_group in aws_cloudwatch_log_group.logs : log_type => {
      name = log_group.name
      arn  = log_group.arn
    }
  }
}

output "vpc_flow_logs_role_arn" {
  description = "VPC Flow Logs가 CloudWatch Logs에 기록할 때 사용하는 IAM 역할 ARN"
  value       = aws_iam_role.vpc_flow_logs.arn
  depends_on  = [aws_iam_role_policy.vpc_flow_logs]
}
