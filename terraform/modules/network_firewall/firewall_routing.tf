# TGW에서 도착한 통신을 같은 AZ의 Network Firewall로 보낸다.
# 반환 경로인 방화벽 서브넷 → TGW는 기존 inspection_network 모듈이 관리한다.
resource "aws_route" "transit_to_firewall" {
  route_table_id         = var.transit_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = local.firewall_endpoint_id
}
