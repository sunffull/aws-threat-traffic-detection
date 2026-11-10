output "customer_managed_key_arn" {
  description = "S3·EBS·CloudWatch Logs·CloudTrail 암호화에 지정할 고객 관리형 키 ARN"
  value       = aws_kms_key.customer_managed.arn
}

output "web_acl_arn" {
  description = "내부 ALB에 연결하는 WAF Web ACL ARN"
  value       = module.web_application_firewall.web_acl.arn
}
