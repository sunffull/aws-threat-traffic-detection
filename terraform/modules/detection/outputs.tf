output "guardduty_detector_id" {
  description = "GuardDuty 샘플 Finding 생성에 사용할 detector ID"
  value       = try(aws_guardduty_detector.threat_detection[0].id, null)
}
output "guardduty_event_rule_name" {
  value = try(aws_cloudwatch_event_rule.guardduty_high_severity[0].name, null)
}
output "config_recorder_role_arn" {
  description = "기존 로그 버킷·KMS 키 정책 검토 시 사용할 Config 역할"
  value       = try(aws_iam_role.config_recorder[0].arn, null)
}
output "macie_job_id" {
  value = try(aws_macie2_classification_job.synthetic_customers[0].id, null)
}
output "macie_service_role_arn" {
  value = try(aws_macie2_account.sensitive_data_discovery[0].service_role, null)
}
