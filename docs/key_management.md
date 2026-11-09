# 키 관리 절차 (WBS 3.3)

감독규정 제19조②의 "키의 주입·운용·갱신·폐기 절차"를 고객 관리형 KMS 키 1개로 구현한다. 조항 표기는 `project-reference/보운활_WBS_1015.xlsx`의 '규제 비교매트릭스' 시트를 따른다.
코드는 `terraform/modules/encryption/encryption.tf`에 있다.

## 1. 왜 고객 관리형 키인가

AWS 관리형 키(`aws/s3`, `aws/ebs` 등)는 키 정책 변경, 수동 교체, 삭제 예약이 모두 불가하고 자동 교체 주기도 고정이다.
감독규정 제19조② 절차를 시연하거나 증빙하려면 이 동작들을 사용자가 직접 할 수 있어야 하므로 고객 관리형 키를 쓴다.

비용: 키 1개당 월 $1, 시간 단위 일할 계산(시연 하루 약 $0.03). API 요청은 월 2만 건까지 프리 티어. 삭제 예약(pending deletion) 상태에서는 요금이 붙지 않는다.

## 2. 키 구성

| 항목 | 값 | 근거 |
|---|---|---|
| 별칭 | `alias/cnb-customer-managed` | 하드코딩 없이 별칭·output으로 참조 |
| 자동 교체 | 활성, 365일(`key_rotation_period_in_days`) | 갱신 절차 |
| 삭제 대기 기간 | 7일(`key_deletion_window_in_days`) | 폐기 전 취소 가능 구간 |
| EBS 기본 암호화 | 리전 기본값 활성 + 기본 키를 이 키로 지정 | 3.1 EC2 코드가 `kms_key_id`를 빠뜨려도 암호화 보장 |

키 정책 허용 주체:

| Sid | 주체 | 허용 동작 | 이유 |
|---|---|---|---|
| `AllowAccountIamPolicies` | 계정 주체(`:root`) | `kms:*` | IAM 정책으로 권한을 위임하고 키가 관리 불가 상태가 되는 것을 막음(AWS 기본 키 정책) |
| `DenyKeyModificationExceptAdministrators` | 키 관리자·루트 외 전원 | 정책 변경·삭제 예약·비활성화·별칭·태그 변경 **거부** | 안내서 4.3 최소인원. `Infra-readonly`에도 PowerUserAccess가 있어, 거부하지 않으면 계정 위임 문장을 통해 키를 바꿀 수 있음 |
| `AllowKeyAdministrators` | Infra-admin(hckim, smdo) | 관리 동작(정책 변경·교체·삭제 예약) | 안내서 4.3 키별 관리자 지정 |
| `AllowKeyUsers`, `AllowKeyUsersAttachPersistentResources` | Infra-admin(hckim, smdo) | 암호화·복호화, AWS 서비스용 grant | 안내서 4.4 목적별 사용 권한 |
| `AllowCloudWatchLogsEncryption` | `logs.ap-northeast-2.amazonaws.com` | Encrypt·Decrypt·GenerateDataKey 등 | 로그 그룹 암호화. 이 계정·리전 로그 그룹으로 한정 |
| `AllowCloudTrailEncryption`·`Decrypt`·`DescribeKey` | `cloudtrail.amazonaws.com` | GenerateDataKey, Decrypt, DescribeKey | Trail `cnb-cloudtrail` 하나로 한정(`aws:SourceArn`) |
| `AllowCloudWatchAlarmsPublishToEncryptedTopic` | `cloudwatch.amazonaws.com` | GenerateDataKey, Decrypt | 3.2 차단 알람이 암호화된 SNS 토픽에 게시 |

키 정책 주체로 IAM 그룹을 쓸 수 없어서, 루트 `main.tf`에 IAM 사용자 이름을 적고 계정 ID는 실행 시 조회해 ARN을 만든다. Infra-admin 그룹 구성이 바뀌면 `key_administrator_iam_user_names`·`key_user_iam_user_names`도 PR로 함께 바꾼다. 이 PR 이력이 관리자 부여 현황 기록이 된다.

조회 동작(Describe·Get·List)은 거부하지 않는다. Infra-readonly 그룹도 `terraform plan`에서 키 정책을 읽어야 하고, 암호화된 로그 그룹을 조회할 때 키 사용 권한이 필요하기 때문이다.

Lambda 환경 변수 암호화(4.3)는 서비스 주체가 아니라 함수를 만드는 사람과 실행 역할의 권한으로 동작한다. 4.3 담당자를 키 사용자로 넣거나 실행 역할에 `kms:Decrypt`를 준다.

## 3. 등급별 차등 적용

| 등급 | 대상 | 암호화 | 적용 위치 |
|---|---|---|---|
| S | Terraform state | 이 키(SSE-KMS, 버킷 키 활성) | 버킷 기본 암호화(아래 4.3) |
| S | CloudTrail·로그 버킷 | 이 키(SSE-KMS, 버킷 키 활성) | 3.2 logging 모듈 |
| S | CloudWatch 로그 그룹 | 이 키 | 3.2 logging 모듈 `kms_key_id` |
| S | 웹서버·DB 루트 EBS | 이 키 | 계정 기본값 + 3.1 `root_block_device` |
| S | 합성 고객 데이터 버킷 | 이 키(SSE-KMS, 버킷 키 활성) | 4.0 |
| O | S3 서버 액세스 로그 버킷 | SSE-S3 | S3 서버 액세스 로그 대상 버킷은 SSE-KMS를 지원하지 않음 |
| O | 공지·정적 페이지·문서 | 기본 암호화(SSE-S3) | - |

무엇을 왜 다르게 했는지는 5.2 결과보고서에 이 표를 옮겨 적는다.

## 4. 절차

### 4.1 주입(생성)

1. `terraform plan`에서 `module.encryption.aws_kms_key.customer_managed`, `aws_ebs_default_kms_key.ebs`를 확인한다.
2. `terraform apply`(해찬)로 키와 별칭을 만든다.
3. 확인:

```bash
aws kms describe-key --key-id alias/cnb-customer-managed --query "KeyMetadata.[KeyState,KeyManager]"
```

```bash
aws ec2 get-ebs-default-kms-key-id
```

`["Enabled", "CUSTOMER"]`이고 기본 EBS 키가 이 키의 ARN이면 완료.

### 4.2 운용(다른 모듈에서 사용)

키 ARN은 루트 output `customer_managed_key_arn`과 `module.encryption.customer_managed_key.arn`으로 넘긴다. ARN을 `.tf`에 직접 적지 않는다.

```hcl
# 3.1 EC2
root_block_device {
  encrypted  = true
  kms_key_id = module.encryption.customer_managed_key.arn
}

# 3.2 / 4.0 S3 버킷
resource "aws_s3_bucket_server_side_encryption_configuration" "example" {
  bucket = aws_s3_bucket.example.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = true
  }
}

# 3.2 CloudWatch 로그 그룹 / CloudTrail / SNS 토픽(kms_master_key_id)
kms_key_id = var.kms_key_arn
```

CloudTrail은 버킷 기본 암호화에만 맡기지 말고 Trail에 `kms_key_id`를 지정한다. 키 정책이 CloudTrail 암호화 컨텍스트와 Trail ARN을 조건으로 허용하기 때문이다.

### 4.3 Terraform state 버킷 암호화

state 버킷(`cnb-terraform-state-e84fa8`)은 Terraform 밖에서 만든 백엔드라 CLI로 기본 암호화를 바꾼다. apply로 키가 생긴 뒤 1회 실행한다.

현재(2026-11-09) state 버킷은 SSE-S3(AES256)이다. 1.0의 `cnb-guardrails` 정책이 이 버킷의 `s3:PutEncryptionConfiguration`을 두 그룹 모두에게 거부하므로, 아래 명령은 지금 그대로는 실패한다. 실행하려면 가드레일에서 이 동작을 잠시 빼고 실행 후 되돌려야 한다. 이 절차를 쓸지는 1.0 담당자(승민)가 정한다.

```bash
aws s3api put-bucket-encryption --bucket cnb-terraform-state-e84fa8 --server-side-encryption-configuration "{\"Rules\":[{\"ApplyServerSideEncryptionByDefault\":{\"SSEAlgorithm\":\"aws:kms\",\"KMSMasterKeyID\":\"alias/cnb-customer-managed\"},\"BucketKeyEnabled\":true}]}"
```

기존 state 객체는 다음 apply에서 다시 쓰일 때 이 키로 암호화된다.

### 4.4 갱신(교체)

- 자동 교체: 365일마다 AWS가 새 키 자료를 만든다. 키 ID·ARN은 그대로라 코드 변경이 없다.
- 수동 교체(시연용): 즉시 새 키 자료로 교체한다. 예전 자료로 암호화된 데이터도 계속 복호화된다.

```bash
aws kms rotate-key-on-demand --key-id alias/cnb-customer-managed
```

```bash
aws kms list-key-rotations --key-id alias/cnb-customer-managed
```

### 4.5 비활성화와 유출 대응

키 유출이 의심되면 먼저 비활성화해 모든 암호화·복호화를 멈춘다. 삭제와 달리 즉시 되돌릴 수 있다.

```bash
aws kms disable-key --key-id alias/cnb-customer-managed
```

```bash
aws kms enable-key --key-id alias/cnb-customer-managed
```

유출이 확인되면 새 키를 만들어 별칭을 옮기고(`aws kms update-alias`), 데이터를 새 키로 다시 암호화한 뒤 예전 키를 삭제 예약한다.

### 4.6 권한 현황 점검과 알고리즘 확인

키 정책에 등록된 관리자·사용자를 확인한다(안내서 4.3·4.4).

```bash
aws kms get-key-policy --key-id alias/cnb-customer-managed --policy-name default --output text
```

KMS 관리 권한을 IAM으로 받은 주체를 확인한다.

```bash
aws iam list-entities-for-policy --policy-arn arn:aws:iam::aws:policy/AWSKeyManagementServicePowerUser
```

알고리즘이 `SYMMETRIC_DEFAULT`(AES-256-GCM)인지 확인한다(안내서 4.5).

```bash
aws kms describe-key --key-id alias/cnb-customer-managed --query "KeyMetadata.EncryptionAlgorithms"
```

### 4.7 폐기(삭제 예약) — 5.3 정리 시

이 키로 암호화된 state를 같은 state가 관리한다. destroy 중에 키가 삭제 대기 상태로 바뀌면 이후 state 쓰기가 `KMSInvalidStateException`으로 실패하므로 아래 순서를 지킨다.

1. 보고서에 쓸 로그를 먼저 내려받는다. 키가 삭제 대기 상태가 되면 로그 그룹·버킷의 암호화된 로그를 읽을 수 없다.
2. state 버킷 기본 암호화를 SSE-S3로 되돌린다.

```bash
aws s3api put-bucket-encryption --bucket cnb-terraform-state-e84fa8 --server-side-encryption-configuration "{\"Rules\":[{\"ApplyServerSideEncryptionByDefault\":{\"SSEAlgorithm\":\"AES256\"}}]}"
```

3. `terraform destroy`. 키는 즉시 지워지지 않고 7일 삭제 대기 상태가 된다(요금 없음). EBS 기본 암호화 설정도 함께 해제된다.
4. 확인:

```bash
aws kms describe-key --key-id <키 ID> --query "KeyMetadata.[KeyState,DeletionDate]"
```

`PendingDeletion`과 삭제 예정일을 캡처해 5.3 정리 증빙에 넣는다.

5. 대기 기간 안에 복구가 필요하면 다음 명령으로 취소한다.

```bash
aws kms cancel-key-deletion --key-id <키 ID>
```

## 5. 해설서·이용가이드 요구사항 대응

| 요구사항 | 근거 | 대응 |
|---|---|---|
| 암호키는 전담 담당자를 지정해 관리하고, 생성·운용·주입·폐기는 지정 담당자가 직접 수행 | 해설서 제19조 해설 | 키 정책 `AllowKeyAdministrators`에 지정 담당자만 등록(2절). `terraform apply`는 지정된 1인이 실행 |
| 하드코딩된 키로 암호화 금지 | 해설서 제19조 해설 | 6절 |
| 실 시스템 키와 테스트 키를 같은 키로 쓰지 않음 | 해설서 제19조 해설 | 시연 환경이 하나뿐이라 키 1개. 운영 환경이라면 환경별로 키를 분리해야 하며, 이를 한계로 5.2에 기재 |
| 키 명세와 실제 시스템의 키를 주기적으로 대사 | 해설서 제19조 개선요구 사례 | 4.6절 명령 결과(키 정책·알고리즘·교체 이력)를 이 문서의 2절 표와 대조 |
| 중요 가상자원은 고객 관리 키로 암호화, HSM 권장 | 이용가이드 별표2의4 5) | KMS 키는 FIPS 140-3 검증 HSM 안에서 생성·보관되며 밖으로 나오지 않음 |

## 6. 하드코딩 금지

- 키 자료는 KMS 밖으로 나오지 않는다. 코드에는 키 ARN도 적지 않고 모듈 output으로만 참조한다.
- Access Key는 발급하지 않고 `aws login`으로만 인증한다.
- git-secrets 훅(1.4)으로 AWS 자격 증명 패턴이 담긴 커밋을 차단한다.
