output "web_acl" {
  description = "Web ACL의 이름과 ARN"
  value = {
    name = aws_wafv2_web_acl.web_acl.name
    arn  = aws_wafv2_web_acl.web_acl.arn
  }
}
