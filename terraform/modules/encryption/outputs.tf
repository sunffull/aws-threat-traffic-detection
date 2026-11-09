output "customer_managed_key" {
  description = "S등급 데이터 암호화에 사용할 고객 관리형 키의 ID, ARN, 별칭"
  value = {
    id         = aws_kms_key.customer_managed.key_id
    arn        = aws_kms_key.customer_managed.arn
    alias_name = aws_kms_alias.customer_managed.name
  }
}
