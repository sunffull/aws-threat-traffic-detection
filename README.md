# aws-threat-traffic-detection

보안시스템 운용과 활용 악성 트래픽 탐지 및 차단 환경 구현 프로젝트

## 프로젝트 관련 문서

- [프로젝트 WBS 안내](https://claude.ai/artifact/Dn9XJoDdU8dCAWehhLvCzT)

## 시연 환경 구축 및 검증

팀 AWS 계정의 서울 리전(`ap-northeast-2`)에 시연 환경을 구축합니다. 배포 전에는 아래 7단계를 순서대로 진행합니다.

| 단계 | 준비 절차 | 준비할 내용 |
| --- | --- | --- |
| 1 | [ALB용 HTTPS 인증서](docs/step1_alb-https-certificate.md) | ACM에서 유효한 인증서를 확인하고, 없으면 등록합니다. |
| 2 | [Slack 웹훅 등록](docs/step2_slack-webhook.md) | 웹훅 URL을 SSM에 저장하고 파라미터 이름을 기록합니다. |
| 3 | [시나리오 5 승인 객체 준비](docs/step3_s3-approved-object.md) | S3에 공지 파일을 올리고 객체 ARN을 기록합니다. |
| 4 | [웹서버 골든 AMI 준비](docs/step4_web-golden-ami.md) | 상태가 `available`인 이미지의 AMI ID를 기록합니다. |
| 5 | [VPN 인증서 발급](docs/step5_vpn-certificates.md) | 배포 전에는 1~3절에 따라 인증서와 서버 설치 파일을 준비합니다. |
| 6 | [관리형 탐지 서비스 설정](docs/step6_detection-setup.md) | 기존 서비스와 무료 체험 기간, 과금 조건을 확인하고 시연에 사용할 서비스와 알림을 선택합니다. |
| 7 | [배포용 Terraform 변수 설정](docs/step7_demo-tfvars.md) | 2~4단계에서 확보한 값과 6단계에서 선택한 설정을 `tfvars`에 반영하고 배포 계획을 검토합니다. |

**배포 시** 지정 배포 담당자(승민)가 7단계의 `terraform plan` 결과를 검토한 뒤 `terraform apply`를 실행합니다. 이때 선택한 탐지 서비스와 알림이 활성화됩니다.

**배포 후**에는 다음 항목을 확인합니다.

1. [5단계 4절](docs/step5_vpn-certificates.md#4-eip-확인과-사람별-ovpn-생성-승민-pc-apply-직후)에서 VPN 서버의 공인 IP로 팀원별 `.ovpn` 파일을 생성합니다.
2. [VPN 서버 설정](scripts/vpn/README.md)과 [웹앱 설치](scripts/web/README.md)를 진행하고 내부망 접속과 웹앱 동작을 확인합니다.
3. [6단계 확인 절](docs/step6_detection-setup.md#확인)에 따라 탐지 결과와 Slack 알림 수신 여부를 확인합니다.

## 프로젝트 구조도

(추가 예정)
