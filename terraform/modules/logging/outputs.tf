output "cloudtrail_bucket" {
  description = "CloudTrail 로그 저장 버킷의 ID와 ARN"
  value = {
    id  = aws_s3_bucket.cloudtrail.id
    arn = aws_s3_bucket.cloudtrail.arn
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

output "config_delivery_destination" {
  description = "AWS Config 전달 채널에서 사용할 버킷 이름과 객체 키 접두사"
  value = {
    s3_bucket_name = aws_s3_bucket.cloudtrail.id
    s3_key_prefix  = local.config_key_prefix
  }

  depends_on = [
    aws_s3_bucket_policy.cloudtrail,
    aws_s3_bucket_server_side_encryption_configuration.cloudtrail,
  ]
}

output "security_alarm_topic_arn" {
  description = "누적 차단 알람을 전달하는 SNS 토픽 ARN"
  value       = aws_sns_topic.security_alarms.arn
}

output "vpc_flow_logs_role_arn" {
  description = "VPC Flow Logs가 CloudWatch Logs에 기록할 때 사용하는 IAM 역할 ARN"
  value       = aws_iam_role.vpc_flow_logs.arn
  depends_on  = [aws_iam_role_policy.vpc_flow_logs]
}
