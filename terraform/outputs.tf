output "vpn_server_public_ip" {
  description = "VPN 서버 접속용 EIP"
  value       = module.demilitarized_zone.vpn_server_public_ip
}

output "web_server_alb_dns_name" {
  description = "VPN 연결 후 접근할 웹 서버 ALB의 DNS"
  value       = module.internal_network.web_server_alb_dns_name
}
