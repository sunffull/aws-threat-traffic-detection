output "s3_endpoint" {
  description = "내부망 S3 Gateway 엔드포인트의 ID와 관리형 prefix list ID"

  value = {
    id             = aws_vpc_endpoint.s3.id
    prefix_list_id = aws_vpc_endpoint.s3.prefix_list_id
  }
}
