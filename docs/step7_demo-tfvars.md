---
name: demo-tfvars
description: 시연에 사용할 Terraform 변수 파일을 저장소 밖에 준비하고 배포 계획과 단계별 설정을 확인하는 절차다.
---

# 7단계. 배포용 Terraform 변수 설정

이 문서는 시연 환경을 배포하기 위해 Terraform 변수 파일(`tfvars`)을 작성하고 배포 계획을 검토하는 절차를 안내합니다. 2~4단계에서 준비한 Slack 웹훅 파라미터 이름, S3 객체 ARN, 웹서버 AMI ID와 6단계에서 선택한 탐지 서비스 및 알림 설정을 반영하는 방법을 설명합니다.

## 대상과 실행 범위

배포 담당자(승민)는 최초 배포부터 WBS 5.3 정리까지 모든 `plan`, `apply`, `destroy`에 동일한 파일을 `-var-file`로 지정합니다. 설정을 바꿀 때는 파일을 수정해 적용합니다.

## 사전 조건

[1~6단계](../README.md#시연-환경-구축-및-검증)의 배포 전 준비를 마치고, 팀 계정과 공유 백엔드에 접근할 수 있는 터미널에서 저장소 루트로 이동합니다. 5단계에서 사용한 VPN 작업 터미널은 배포 직후까지 열어 둡니다.

## 절차

배포용 파일이 없을 때만 [예시 파일](../terraform/demo.tfvars.example)을 저장소 밖에 복사합니다. 4단계에서 이미 AMI ID를 반영했다면 그 파일을 그대로 사용합니다. 웹훅 URL과 개인키 등 비밀값은 넣지 않습니다.

```bash
cp terraform/demo.tfvars.example ~/cnb-demo.tfvars
```

배포 전에 아래 값을 채웁니다. 표의 순서 번호는 WBS 4.6 시연 순서를 가리킵니다.

| 변수 | 예시 값 | 설명 |
|---|---|---|
| `enable_guardduty`, `enable_securityhub`, `enable_access_analyzer` | `true` | [6단계](step6_detection-setup.md)에서 선택한 서비스만 `true`로 설정하고 나머지는 `false`로 설정합니다. 시연 순서 1에서 배포할 때 활성화됩니다. |
| `enable_security_notifications` | `true` | Slack 알림 Lambda 생성 |
| `slack_webhook_parameter_name` | `/cnb/slack-webhook-url` | [2단계](step2_slack-webhook.md)에서 등록한 SSM 파라미터 이름 |
| `enable_notification_alarm_subscription` | `true` | 차단·탐지 알람 SNS를 Lambda에 연결 |
| `web_server_ami_id` | `ami-…` | [4단계](step4_web-golden-ami.md) 골든 AMI ID. `build_golden_ami.sh`에 tfvars 경로를 주면 자동으로 채워집니다. 비우면 Ubuntu 공식 AMI로 시작하므로 [웹앱 설치](../scripts/web/README.md) 2절의 `install_mode` 절차가 필요합니다 |
| `s3_read_object_arns` | `["arn:aws:s3:::…/approved/notice-a.txt"]` | [3단계](step3_s3-approved-object.md) 승인 객체 ARN |
| `enable_firewall_detection_rules` | `false` → 순서 10에서 `true` | NFW 탐지 룰 그룹 연결 |
| `enable_web_acl_association` | `false` → 순서 11에서 줄 삭제 | Web ACL을 ALB에 연결(기본 `true`) |
| `install_mode` | `false` | 골든 AMI를 쓸 수 없을 때만 `true`로 설치 후 `false` |
| `scenario7_route` | `false` → 순서 19에서 `true` → 바로 `false` | 시나리오 7 임시 인터넷 경로 |

처음 배포해 오탐을 확인할 때만 순서 11에서 `waf_rule_action_mode = "COUNT"`를 추가하고, 확인이 끝나면 그 줄을 지웁니다(기본 `BLOCK`).

## 확인

```bash
terraform -chdir=terraform plan -var-file="$HOME/cnb-demo.tfvars"
```

지정 배포 담당자(승민)가 계획에 표시된 AMI와 S3 객체 ARN, 탐지 서비스와 알림 설정을 검토합니다. [6단계의 배포 시 활성화 절차](step6_detection-setup.md#3-배포-시-활성화-wbs-46)에 따라 증빙을 남긴 뒤 같은 변수 파일로 `terraform apply`를 실행합니다.

배포 직후에는 [5단계 4절](step5_vpn-certificates.md#4-eip-확인과-사람별-ovpn-생성-승민-pc-apply-직후)로 돌아가 팀원별 VPN 프로필을 만듭니다. [6단계 확인 절](step6_detection-setup.md#확인)에서 탐지 결과와 Slack 알림 수신 여부도 확인합니다.
