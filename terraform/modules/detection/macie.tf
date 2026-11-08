# 3.7 선택 기능. 서비스 활성화와 합성 파일 검사 실행을 별도 제어.
resource "aws_macie2_account" "sensitive_data_discovery" {
  count  = var.enable_macie ? 1 : 0
  status = "ENABLED"
}

# 검사 결과 저장에는 고객 관리형 KMS 키가 필요함.
# 저장 버킷/키의 Macie 서비스 권한은 담당자가 기존 정책에 병합해야 함.
resource "aws_macie2_classification_export_configuration" "discovery_results" {
  count = var.enable_macie_job ? 1 : 0
  s3_destination {
    bucket_name = var.macie_results_bucket_name
    key_prefix  = "macie-results"
    kms_key_arn = var.macie_results_kms_key_arn
  }
  depends_on = [aws_macie2_account.sensitive_data_discovery]
}

# 합성 표식 검증용. 이것을 실제 개인정보 탐지나 S등급 판정으로 보고하지 않음.
resource "aws_macie2_custom_data_identifier" "synthetic_customer_marker" {
  count       = var.enable_macie_job ? 1 : 0
  name_prefix = "${var.project_name}-synthetic-customer-"
  description = "Synthetic CNB demonstration marker; not real personal information"
  regex       = "CNB-DEMO-[0-9]{6}"
  depends_on  = [aws_macie2_account.sensitive_data_discovery]
}

resource "aws_macie2_classification_job" "synthetic_customers" {
  count                      = var.enable_macie_job ? 1 : 0
  name_prefix                = "${var.project_name}-synthetic-customers-"
  description                = "One-time scan of synthetic demonstration files only"
  job_type                   = "ONE_TIME"
  sampling_percentage        = 100
  custom_data_identifier_ids = [aws_macie2_custom_data_identifier.synthetic_customer_marker[0].id]
  s3_job_definition {
    bucket_definitions {
      account_id = data.aws_caller_identity.detection_account[0].account_id
      buckets    = [var.macie_source_bucket_name]
    }
    scoping {
      includes {
        and {
          simple_scope_term {
            key        = "OBJECT_KEY"
            comparator = "STARTS_WITH"
            values     = [var.macie_source_prefix]
          }
        }
      }
    }
  }
  depends_on = [aws_macie2_classification_export_configuration.discovery_results]
}
