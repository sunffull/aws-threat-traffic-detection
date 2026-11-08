output "vpc_id" {
  description = "DMZ VPC ID"
  value       = aws_vpc.dmz.id
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 DMZ 서브넷 ID"
  value       = [aws_subnet.transit.id]
}

output "vpn_server_public_ip" {
  description = "VPN 서버 접속용 EIP"
  value       = aws_eip.vpn_server_eip.public_ip
}

output "vpn_client_cidr_block" {
  description = "VPN 사용자 대역 CIDR"
  value       = var.vpn_client_cidr_block
}
