output "web_acl_arn" {
  description = "내부 ALB에 연결하는 WAF Web ACL ARN"
  value       = module.web_application_firewall.web_acl.arn
}
