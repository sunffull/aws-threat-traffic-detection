---
name: demo-prerequisites
description: 팀 계정(서울 리전)에 시연 환경을 다시 띄우기 전에 Terraform 밖에서 준비할 인증서·SSM 파라미터·S3 객체·골든 AMI·VPN 인증서·tfvars를 순서대로 안내하는 문서이며, 지정 배포 담당자가 실행하는 `terraform apply`나 링크한 문서의 세부 절차를 대신하지 않는다.
---

# 시연 환경 재현 준비물

## 대상과 실행 범위

Terraform 밖에서 미리 준비해야 하는 것과 그 절차를 한곳에 모은 문서입니다. 팀 계정(서울 리전 `ap-northeast-2`)에서 예행·시연 환경을 다시 띄울 때 이 문서를 위에서부터 따라갑니다. `terraform apply`는 지정 배포 담당자(승민)가 실행합니다.

## 절차

| 순서 | 준비물 | 언제 | 절차 |
|---|---|---|---|
| 1 | ALB용 ACM 인증서 | 계정에 없을 때 1회(만료 60일) | [alb-https-certificate.md](alb-https-certificate.md) |
| 2 | Slack 웹훅 SSM 파라미터 | 계정에 없을 때 1회 | 이 문서 1절 |
| 3 | 시나리오5 승인 S3 객체 | apply 전 1회 | 이 문서 2절 |
| 4 | 웹서버 골든 AMI | apply 전 1회(`build_web_ami.sh`가 바뀔 때만 다시) | [scripts/web/README.md](../scripts/web/README.md) 0절, `bash scripts/web/build_golden_ami.sh <tfvars 경로>` |
| 5 | VPN 인증서(PKI)와 사람별 `.ovpn` | 배포 전 1회, `.ovpn`은 apply 직후 | [scripts/vpn/README.md](../scripts/vpn/README.md) 1~4절 |
| 6 | 배포용 tfvars | apply 전 | 이 문서 3절, [demo.tfvars.example](../terraform/demo.tfvars.example) |

### 1. Slack 웹훅 SSM 파라미터

알림 Lambda는 실행할 때 SSM Parameter Store의 SecureString에서 웹훅 주소를 읽습니다. Terraform에는 파라미터 이름만 넘깁니다. 값을 Terraform으로 다루면 state에 평문으로 남기 때문입니다.

```bash
read -rs -p 'Slack 웹훅 URL ' SLACK_WEBHOOK_URL; printf '\n'
aws ssm put-parameter --name /cnb/slack-webhook-url --type SecureString --value "$SLACK_WEBHOOK_URL"
unset SLACK_WEBHOOK_URL
aws ssm describe-parameters --parameter-filters Key=Name,Values=/cnb/slack-webhook-url --query "Parameters[].[Name,Type,KeyId]" --output text
```

- 웹훅 URL은 숨김 입력으로 받아 셸 기록에 남기지 않습니다.
- 키를 지정하지 않으면 AWS 관리형 키 `alias/aws/ssm`으로 암호화됩니다. 마지막 줄에 `SecureString`과 `alias/aws/ssm`이 나와야 합니다.
- 이름을 바꾸면 tfvars의 `slack_webhook_parameter_name`도 같은 값으로 바꿉니다.

### 2. 시나리오5 승인 S3 객체

시나리오5는 웹서버가 승인된 객체(A)만 내부망 S3 엔드포인트로 읽을 수 있는지 봅니다. 엔드포인트 정책은 tfvars `s3_read_object_arns`에 적은 객체의 `GetObject`만 허용하고, 목록이 비면 모두 거부합니다. 비교용 객체 B는 만들지 않습니다.

```bash
export AWS_DEFAULT_REGION=ap-northeast-2
S3_BUCKET="cnb-scenario5-approved-$(openssl rand -hex 3)"
aws s3api create-bucket --bucket "$S3_BUCKET" --create-bucket-configuration LocationConstraint=ap-northeast-2
aws s3api put-public-access-block --bucket "$S3_BUCKET" --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$S3_BUCKET" --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
printf 'CNB 공지(O등급 합성 데이터). 시나리오5 승인 객체 A. 개인정보 없음.\n' > notice-a.txt
aws s3api put-object --bucket "$S3_BUCKET" --key approved/notice-a.txt --body notice-a.txt --server-side-encryption AES256
rm notice-a.txt
aws s3api head-object --bucket "$S3_BUCKET" --key approved/notice-a.txt --query ServerSideEncryption --output text
printf 'arn:aws:s3:::%s/approved/notice-a.txt\n' "$S3_BUCKET"
```

- `head-object` 결과가 `AES256`이어야 합니다. 마지막 줄의 ARN을 tfvars `s3_read_object_arns`에 넣습니다.
- 객체에는 O등급(공지) 합성 문구만 넣습니다. S등급 합성 데이터는 웹서버 MariaDB에만 둡니다.
- 버킷 이름은 전 세계에서 하나뿐이어야 해서 무작위 접미사를 붙입니다.
- 시연 순서18 직전에 `aws s3 presign "s3://<버킷>/approved/notice-a.txt" --expires-in 300`으로 서명 URL을 발급합니다.

### 3. 배포용 tfvars

[demo.tfvars.example](../terraform/demo.tfvars.example)을 저장소 밖(배포 담당자 PC)에 복사해 값을 채웁니다. 비밀값은 넣지 않습니다. 배포부터 5.3 정리까지의 모든 plan/apply/destroy에 `-var-file`로 이 파일 하나만 쓰고, 상태를 바꿀 때는 파일을 고칩니다(`-var` 단독 사용 금지).

```bash
cp terraform/demo.tfvars.example ~/cnb-demo.tfvars
terraform -chdir=terraform plan -var-file="$HOME/cnb-demo.tfvars"
```

| 변수 | 예시 값 | 설명 |
|---|---|---|
| `enable_guardduty`, `enable_securityhub`, `enable_access_analyzer` | `true` | 관리형 탐지 서비스. 순서1 apply에서 함께 켭니다 |
| `enable_security_notifications` | `true` | Slack 알림 Lambda 생성 |
| `slack_webhook_parameter_name` | `/cnb/slack-webhook-url` | 1절에서 만든 SSM 파라미터 이름 |
| `enable_notification_alarm_subscription` | `true` | 차단·탐지 알람 SNS를 Lambda에 연결 |
| `web_server_ami_id` | `ami-…` | 4번 골든 AMI ID. `build_golden_ami.sh`에 tfvars 경로를 주면 자동으로 채워집니다. 비우면 Ubuntu 공식 AMI로 뜨고 대비책(`install_mode`) 경로를 써야 합니다 |
| `s3_read_object_arns` | `["arn:aws:s3:::…/approved/notice-a.txt"]` | 2절 승인 객체 ARN |
| `enable_firewall_detection_rules` | `false` → 순서10에서 `true` | NFW 탐지 룰 그룹 연결 |
| `enable_web_acl_association` | `false` → 순서11에서 줄 삭제 | Web ACL을 ALB에 연결(기본 `true`) |
| `install_mode` | `false` | 골든 AMI를 쓸 수 없을 때만 `true`로 설치 후 `false` |
| `scenario7_route` | `false` → 순서19에서 `true` → 바로 `false` | 시나리오7 임시 인터넷 경로 |

처음 배포해 오탐을 확인할 때만 순서11에서 `waf_rule_action_mode = "COUNT"`를 추가하고, 확인이 끝나면 그 줄을 지웁니다(기본 `BLOCK`).

## 확인

준비가 끝났는지는 아래 명령으로 확인합니다. 출력이 하나라도 비어 있으면 해당 순서를 다시 봅니다.

```bash
export AWS_DEFAULT_REGION=ap-northeast-2
aws acm list-certificates --query "CertificateSummaryList[?DomainName=='*.ap-northeast-2.elb.amazonaws.com'].[Status,NotAfter]" --output text
aws ssm describe-parameters --parameter-filters Key=Name,Values=/cnb/slack-webhook-url --query "Parameters[].Type" --output text
aws ec2 describe-images --owners self --filters Name=tag:Name,Values=cnb-web-golden --query "Images[].[ImageId,State]" --output text
aws s3api list-buckets --query "Buckets[?starts_with(Name,'cnb-scenario5-approved-')].Name" --output text
```

## 정리

- Slack 웹훅 SSM 파라미터(1절): 5.3 정리 때 `aws ssm delete-parameter --name /cnb/slack-webhook-url`로 지웁니다.
- 시나리오5 승인 S3 객체(2절): 5.3 정리 때 `aws s3 rm "s3://<버킷>" --recursive` 뒤 `aws s3api delete-bucket --bucket <버킷>`으로 지웁니다.
