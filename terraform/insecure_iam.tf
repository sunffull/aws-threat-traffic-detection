// IAM 과도 권한 CI 검증
resource "aws_iam_policy" "insecure_test" {
  name = "insecure-test-policy"

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect   = "Allow"
        Action   = "*"
        Resource = "*"
      }
    ]
  })
}