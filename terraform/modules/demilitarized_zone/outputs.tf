output "vpc_id" {
  description = "DMZ VPC ID"
  value       = aws_vpc.dmz.id
}

output "transit_subnet_ids" {
  description = "TGW 연동을 위한 DMZ 서브넷 ID"
  value       = [aws_subnet.transit.id]
}
