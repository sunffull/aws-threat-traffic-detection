output "vpn_server_public_ip" {
  description = "VPN 서버 접속용 EIP"
  value       = module.demilitarized_zone.vpn_server_public_ip
}

output "customer_managed_key_arn" {
  description = "S3·EBS·CloudWatch Logs·CloudTrail 암호화에 지정할 고객 관리형 키 ARN"
  value       = aws_kms_key.customer_managed.arn
}

output "web_acl_arn" {
  description = "내부 ALB에 연결하는 WAF Web ACL ARN"
  value       = module.web_application_firewall.web_acl.arn
}

output "web_server_alb_dns_name" {
  description = "VPN 연결 후 접근할 웹 서버 ALB의 DNS"
  value       = module.internal_network.web_server_alb_dns_name
}
