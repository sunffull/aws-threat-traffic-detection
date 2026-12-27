---
name: detection-setup
description: WBS 3.7 GuardDuty·Security Hub CSPM·IAM Access Analyzer를 `terraform/modules/detection/`으로 검증·활성화·확인·정리하는 운영 안내입니다. Macie·Inspector와 WBS 4.3의 Lambda 이벤트 처리 및 Slack 전송 구현은 이 문서의 범위에서 제외합니다.
---

# 6단계. 관리형 탐지 서비스 설정

이 문서는 AWS 환경에서 위협 활동, 보안 설정 문제, 외부에 허용된 접근 권한을 탐지하는 관리형 보안 서비스의 구성과 운영 절차를 안내합니다. 시연 전 Terraform 구성 검증부터 서비스 활성화, 탐지 결과 확인, 시연 종료 후 리소스 정리까지 다룹니다.

## 대상과 실행 범위

배포 전에는 서비스별 활성화 이력과 과금 조건을 확인하고 시연에 사용할 서비스와 알림을 선택합니다. [7단계](step7_demo-tfvars.md)에서 선택한 내용을 배포용 변수 파일에 반영합니다. 배포가 끝나면 이 문서의 [확인](#확인) 절로 돌아와 탐지 결과와 Slack 알림을 점검합니다.

WBS 3.7에서 구성하는 서비스와 각 서비스의 역할은 다음과 같습니다.

| 서비스 | 역할 | 활성화 변수 |
| --- | --- | --- |
| GuardDuty | AWS 환경의 의심스러운 활동과 잠재적 위협을 탐지합니다. | `enable_guardduty` |
| Security Hub CSPM | AWS 리소스의 보안 설정을 점검하고 보안 표준 준수 여부를 확인합니다. | `enable_securityhub` |
| IAM Access Analyzer | 계정 외부에 어떤 리소스의 접근 권한을 부여했는지 분석합니다. | `enable_access_analyzer` |

세 서비스는 [Terraform 탐지 모듈](../terraform/modules/detection/)에서 관리합니다. 각 활성화 변수의 기본값은 `false`이며, WBS 4.6에서 시연에 필요한 서비스만 활성화합니다. Macie는 팀 리뷰를 거쳐 제외했고, Inspector는 의도적으로 취약한 웹 애플리케이션을 사용하는 이번 시연의 특성을 고려해 제외했습니다.

### Security Hub CSPM과 AWS Config

Security Hub CSPM을 활성화하면 AWS Config 레코더와 S3 전달 채널을 구성하고 FSBP 및 CIS 5.0.0 표준을 적용합니다.

Config는 `module.logging.config_delivery_destination`에서 기존 로그 버킷과 `config/` 접두사를 받고, `aws_kms_key.customer_managed`로 기록을 암호화합니다. 로그 모듈의 버킷 정책과 탐지 모듈의 Config 역할 정책이 기록 전달 권한을 제공합니다.

### 알림 연동

GuardDuty의 위협 탐지 결과와 방화벽의 차단·탐지 알림은 서로 다른 경로를 거쳐 같은 Lambda 함수에 도착합니다. 이 함수가 알림 내용을 정리해 Slack으로 전송합니다.

#### GuardDuty 탐지 알림

**GuardDuty → EventBridge → Lambda → Slack**

EventBridge는 GuardDuty의 기본 위협 탐지 결과 중 심각도가 7 이상인 이벤트를 선별해 Lambda를 호출합니다. Lambda는 이벤트의 상세 정보(`detail`)에서 탐지 제목이나 위협 유형, 심각도, 출발지 IP 등을 추출해 Slack으로 보냅니다.

#### WAF·Network Firewall 차단 및 탐지 알림

**WAF·Network Firewall → CloudWatch → SNS → Lambda → Slack**

WBS 3.2에서 구성한 CloudWatch 알람은 다음 세 가지 상황을 감시합니다.

- **WAF 차단** — 웹 방화벽이 웹 애플리케이션으로 들어오는 요청을 차단한 경우
- **Network Firewall 차단** — 네트워크 방화벽이 규칙에 따라 트래픽을 차단한 경우
- **Network Firewall 탐지** — 탐지 전용 규칙(SID `1000101` 등)에 따라 트래픽을 허용하면서 의심스러운 활동을 기록한 경우

각 알람이 설정된 임계값에 도달해 `ALARM` 상태로 전환되면 SNS가 Lambda를 호출합니다. Lambda는 최근 5분간의 로그에서 관련 규칙, 출발지 IP, 목적지 IP 또는 요청 경로를 요약해 Slack 알림에 포함합니다. 같은 알람이 `ALARM` 상태를 유지하는 동안에는 추가 알림을 보내지 않습니다.

#### 알림 연동 설정

WBS 3.7의 탐지 모듈은 EventBridge 규칙과 호출 대상, 호출 권한을 설정합니다. [루트 모듈](../terraform/main.tf)은 `module.alerting.lambda_arn`을 탐지 모듈에 전달해 WBS 4.3에서 구성한 Slack 알림용 Lambda를 호출 대상으로 지정합니다.

Slack 알림을 사용하려면 [7단계 배포용 tfvars](step7_demo-tfvars.md)에 다음 값을 설정합니다.

| 설정 | 동작 |
| --- | --- |
| `enable_security_notifications = true` | 이벤트를 처리하고 Slack으로 전송할 Lambda를 생성합니다. |
| `slack_webhook_parameter_name` | 배포 담당자(승민)가 [2단계](step2_slack-webhook.md)에서 AWS Systems Manager Parameter Store에 `SecureString`으로 등록한 Slack 웹훅의 파라미터 이름을 지정합니다. |
| `enable_notification_alarm_subscription = true` | Lambda가 WBS 3.2에서 생성한 SNS 토픽을 구독해 방화벽 알람을 받습니다. |

## 사전 조건

### 무료 체험 만료일

시연 담당자는 `aws login`으로 프로젝트 계정에 로그인하고 서울 리전(`ap-northeast-2`)의 서비스 활성화 이력을 확인합니다. 기존 Config 레코더, GuardDuty 탐지기 또는 Security Hub CSPM이 있으면 관리 주체를 확인합니다.

활성화일과 만료일은 계정에서 확인한 날짜를 KST로 기록합니다. 콘솔에 남은 일수만 표시되면 확인 날짜와 남은 일수를 함께 기록합니다.

| 서비스 | 무료 체험 기준 | 최초 활성화일 (KST) | 만료일 (KST) | 확인 위치 |
| --- | --- | --- | --- | --- |
| GuardDuty 기본 위협 탐지 | 해당 계정·리전의 첫 활성화 시 30일 | 미확인 | 미확인 | [GuardDuty 콘솔의 사용량](https://docs.aws.amazon.com/guardduty/latest/ug/monitoring_costs.html) |
| Security Hub CSPM | 최초 활성화 시 30일 | 미확인 | 미확인 | [Security Hub CSPM의 설정 → 사용량](https://docs.aws.amazon.com/securityhub/latest/userguide/what-is-securityhub.html) |
| IAM Access Analyzer 외부 접근 분석 | 추가 요금 없이 사용 | 미확인 | 해당 없음 | [IAM Access Analyzer 요금](https://aws.amazon.com/iam/access-analyzer/pricing/) |

AWS Config의 구성 기록은 Security Hub CSPM 무료 체험 중에도 별도 과금될 수 있습니다. [AWS Config 요금](https://aws.amazon.com/config/pricing/)

## 절차

### 1. 배포 전 검증

CI처럼 새로 체크아웃한 작업 디렉터리의 저장소 루트에서 Terraform 1.16.4와 기존 provider 잠금 파일로 검사합니다.

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false -lockfile=readonly
terraform -chdir=terraform validate -no-color
```

PR의 최신 커밋에서 Terraform CI와 Checkov 결과를 확인합니다.

### 2. 시연에 사용할 서비스 선택

[서비스별 활성화 변수](#대상과-실행-범위)와 [알림 연동 설정](#알림-연동-설정)을 확인한 뒤 [7단계](step7_demo-tfvars.md)에서 배포용 변수 파일을 작성합니다. GuardDuty를 사용할 때는 `enable_security_notifications`도 `true`로 지정합니다.

### 3. 배포 시 활성화 (WBS 4.6)

지정 배포 담당자(승민)는 7단계에서 프로젝트의 공유 백엔드를 사용해 `terraform plan`을 실행합니다. 배포 계획에 선택한 서비스가 표시되는지 확인하고 그 결과를 WBS 3.7 완료 증빙으로 남깁니다. Security Hub CSPM을 선택했다면 AWS Config 리소스를, GuardDuty를 선택했다면 EventBridge 규칙을 함께 확인합니다. 이후 `terraform apply`를 실행하면 선택한 서비스가 활성화됩니다.

## 확인

배포 후 활성화한 서비스에 해당하는 항목을 확인합니다.

1. Config 레코더가 시작됐는지, 로그 버킷에 `config/` 경로로 기록이 도착하는지 확인합니다. Security Hub CSPM에서 표준과 점수를 확인합니다. 최초 점수 계산에는 시간이 걸릴 수 있습니다.
2. `aws guardduty list-detectors --region ap-northeast-2`로 탐지기 ID를 확인합니다. 심각도 7 이상인 GuardDuty 샘플 Finding을 하나 생성해 EventBridge → Lambda → Slack 전달을 확인하고, 증빙에 샘플이라고 표시합니다. [GuardDuty 샘플 Finding](https://docs.aws.amazon.com/guardduty/latest/ug/sample_findings.html)
3. Access Analyzer에서 지원 리소스의 외부 접근 분석 결과를 확인합니다.

## 정리

시연 종료 후 WBS 5.3에서 정리합니다.

1. 탐지 서비스의 활성화 변수를 `false`로 돌린 계획을 검토하고 지정 담당자가 반영합니다.
2. Security Hub CSPM과 GuardDuty 상태, Access Analyzer와 Config 레코더 정리 여부를 확인합니다.
3. Config 기록의 보존·삭제는 로그 버킷 담당자와 결정합니다. 공통 로그 버킷과 KMS 키의 정리는 5.3 절차에서 다룹니다.
