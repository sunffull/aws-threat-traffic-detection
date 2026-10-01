// VPC Flow Logs 누락
resource "aws_vpc" "insecure_flow_log_test" {
  cidr_block = "10.99.0.0/16"

  tags = {
    Name = "insecure-flow-log-test-vpc"
  }
}