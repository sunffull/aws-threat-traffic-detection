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
