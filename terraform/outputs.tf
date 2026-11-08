output "vpn_server_public_ip" {
  description = "VPN 서버 접속용 EIP"
  value       = module.demilitarized_zone.vpn_server_public_ip
}
