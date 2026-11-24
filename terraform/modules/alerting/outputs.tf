output "lambda_arn" {
  value = var.enable_security_notifications ? aws_lambda_function.security_notifications[0].arn : ""
}
