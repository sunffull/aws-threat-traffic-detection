resource "aws_cloudtrail" "audit" {
  #checkov:skip=CKV_AWS_35: TODO - WBS 3.3 고객 관리형 KMS 키와 정책 준비 후 CloudTrail의 kms_key_id에 연결
  #checkov:skip=CKV_AWS_252: WBS 3.2의 CloudTrail 범위는 감사 로그의 S3 저장이며 파일 전달 SNS 알림은 구현 범위에서 제외
  #checkov:skip=CKV2_AWS_10: WBS 3.2의 감사 로그는 S3에 저장하고 WBS 4.6에서 S3 저장본으로 검증하므로 CloudWatch Logs 연동 미사용

  name                          = local.cloudtrail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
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
