---
name: detection-setup
description: WBS 3.7 GuardDuty·Security Hub CSPM·IAM Access Analyzer를 `terraform/modules/detection/`으로 검증·활성화·확인·정리하는 운영 안내이며, 범위에서 제외한 Macie·Inspector나 4.3에서 구성하는 Lambda의 GuardDuty 이벤트 처리·Slack 전송에는 쓰지 않는다.
---

# CNB 관리형 탐지 서비스 운영 안내

## 대상과 실행 범위

WBS 3.7의 GuardDuty, Security Hub CSPM, IAM Access Analyzer를 `terraform/modules/detection/`에서 관리한다. 각 활성화 변수의 기본값은 `false`이며, 4.6에서 시연에 필요한 서비스만 켠다. Macie는 팀 리뷰에서 제외했고, Inspector는 의도적으로 취약한 웹앱을 사용하는 이번 시연 범위에서 제외했다.

| 활성화 변수 | 구성 |
| --- | --- |
| `enable_guardduty` | GuardDuty 기본 탐지와 심각도 7 이상 Finding을 전달하는 EventBridge 규칙 |
| `enable_securityhub` | AWS Config 레코더와 S3 전달 채널, Security Hub CSPM의 FSBP 및 CIS 5.0.0 표준 |
| `enable_access_analyzer` | 계정 단위 외부 접근 분석기 |

Config는 `module.logging.config_delivery_destination`에서 기존 로그 버킷과 `config/` 접두사를 받고, `aws_kms_key.customer_managed`로 기록을 암호화한다. 로그 모듈의 버킷 정책과 탐지 모듈의 Config 역할 정책이 기록 전달 권한을 제공한다.

### 알림 연동

GuardDuty 알림은 `module.alerting.lambda_arn`으로 연결한다. 승민이 등록한 SSM SecureString의 이름을 `slack_webhook_parameter_name`에 지정한다. WAF 차단, NFW 차단, NFW 탐지(SID 1000101 등 alert 전용 룰)는 3.2 알람이 ALARM으로 바뀔 때 1건씩 Slack에 보내고, Lambda가 최근 5분 로그를 조회해 룰과 출발지·목적지를 붙인다. 알람 연결은 `enable_notification_alarm_subscription = true`로 기존 SNS 토픽을 구독한다.

탐지 모듈은 EventBridge 규칙, Lambda 대상, 호출 권한을 정의한다. Lambda의 GuardDuty 이벤트 처리와 Slack 전송은 4.3에서 구성한다. Lambda는 EventBridge 이벤트의 `detail`을 읽는다.

## 사전 조건

### 무료 체험 만료일

시연 담당자는 프로젝트 AWS 계정과 서울 리전(`ap-northeast-2`)의 서비스 활성화 이력을 확인한다. 활성화일과 만료일은 계정에서 확인한 날짜를 KST로 기록한다. 콘솔에 남은 일수만 표시되면 확인 날짜와 남은 일수를 함께 기록한다.

| 서비스 | 무료 체험 기준 | 최초 활성화일 (KST) | 만료일 (KST) | 확인 위치 |
| --- | --- | --- | --- | --- |
| GuardDuty 기본 위협 탐지 | 해당 계정·리전의 첫 활성화 시 30일 | 미확인 | 미확인 | [GuardDuty 콘솔의 사용량](https://docs.aws.amazon.com/guardduty/latest/ug/monitoring_costs.html) |
| Security Hub CSPM | 최초 활성화 시 30일 | 미확인 | 미확인 | [Security Hub CSPM의 설정 → 사용량](https://docs.aws.amazon.com/securityhub/latest/userguide/what-is-securityhub.html) |
| IAM Access Analyzer 외부 접근 분석 | 추가 요금 없이 사용 | 미확인 | 해당 없음 | [IAM Access Analyzer 요금](https://aws.amazon.com/iam/access-analyzer/pricing/) |

AWS Config의 구성 기록은 Security Hub CSPM 무료 체험 중에도 별도 과금될 수 있다. [AWS Config 요금](https://aws.amazon.com/config/pricing/)

## 절차

### 1. 배포 전 검증

CI처럼 새로 체크아웃한 작업 디렉터리의 저장소 루트에서 Terraform 1.16.4와 기존 provider 잠금 파일로 검사한다.

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false -lockfile=readonly
terraform -chdir=terraform validate -no-color
```

PR의 최신 커밋에서 Terraform CI와 Checkov 결과를 확인한다. 3.7의 완료 증빙은 프로젝트의 공유 백엔드를 사용하는 `terraform plan`에 활성화한 서비스, Config 및 EventBridge 규칙이 표시되는 결과다.

### 2. 4.6 시연 활성화

1. `aws login`으로 프로젝트 계정에 인증하고 서울 리전을 확인한다. 기존 Config 레코더, GuardDuty 탐지기 또는 CSPM이 있으면 생성 전에 관리 주체를 확인한다.
2. 사용할 서비스의 `enable_*`를 `true`로 지정한다. GuardDuty 알림을 받으려면 `enable_security_notifications`도 `true`로 지정한다.
3. 지정 배포 담당자(승민)가 전체 `terraform plan`을 검토한 뒤 시연에 필요한 서비스를 활성화한다.

## 확인

1. Config 레코더가 시작됐는지, 로그 버킷에 `config/` 경로로 기록이 도착하는지 확인한다. Security Hub CSPM에서 표준과 점수를 확인한다. 최초 점수 계산에는 시간이 걸릴 수 있다.
2. `terraform/`에서 `terraform output -raw detection_guardduty_detector_id`로 탐지기 ID를 확인한다. 심각도 7 이상인 GuardDuty 샘플 Finding을 하나 생성해 EventBridge → Lambda → Slack 전달을 확인하고, 증빙에 샘플이라고 표시한다. [GuardDuty 샘플 Finding](https://docs.aws.amazon.com/guardduty/latest/ug/sample_findings.html)
3. Access Analyzer에서 지원 리소스의 외부 접근 분석 결과를 확인한다.

## 정리

시연 종료 후 WBS 5.3에서 정리한다.

1. 탐지 서비스의 활성화 변수를 `false`로 돌린 계획을 검토하고 지정 담당자가 반영한다.
2. Security Hub CSPM과 GuardDuty 상태, Access Analyzer와 Config 레코더 정리 여부를 확인한다.
3. Config 기록의 보존·삭제는 로그 버킷 담당자와 결정한다. 공통 로그 버킷과 KMS 키의 정리는 5.3 절차에서 다룬다.
