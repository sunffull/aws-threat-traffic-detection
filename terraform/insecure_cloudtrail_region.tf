// CloudTrail Multi-Region 비활성화 CI 검증
resource "aws_cloudtrail" "insecure_region_test" {
  name                          = "insecure-region-test"
  s3_bucket_name                = "dummy-cloudtrail-bucket"
  enable_log_file_validation    = true
  include_global_service_events = true
  is_multi_region_trail         = false
}