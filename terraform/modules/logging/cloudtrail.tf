resource "aws_cloudtrail" "audit" {
  name                          = local.cloudtrail_name
  s3_bucket_name                = aws_s3_bucket.logs["cloudtrail"].id
  enable_logging                = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  event_selector {
    include_management_events = true
    read_write_type           = "All"
  }

  # Trail 생성 시 CloudTrail이 S3 버킷 권한을 확인
  depends_on = [aws_s3_bucket_policy.cloudtrail]
}
