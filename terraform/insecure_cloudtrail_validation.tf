// CloudTrail 로그 파일 무결성 검증 비활성화
resource "aws_cloudtrail" "insecure_validation_test" {
  name                          = "insecure-validation-test"
  s3_bucket_name                = "dummy-cloudtrail-bucket"
  enable_log_file_validation    = false // 로그의 무결성 검증을 끈 상태
  include_global_service_events = true
  is_multi_region_trail         = true
}