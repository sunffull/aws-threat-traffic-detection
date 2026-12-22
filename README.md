# aws-threat-traffic-detection

보안시스템 운영과 활용 과목에서 악성 트래픽 탐지 및 차단 환경을 구현한 프로젝트입니다. 가상 은행 CNB의 웹 서비스를 AWS에 올리고, 외부 접속 구간과 내부망을 나눈 망분리 구조에서 공격 트래픽을 탐지하고 차단하는 환경을 Terraform으로 구성했습니다. 2026년 12월 3일 팀 시연은 이 환경에서 진행했습니다.

- 팀: CNB(클라우드 맥주 아닙니다) — 김도훈, 김민우, 김세진, 김해찬, 도승민(조장)
- 리전: 서울(`ap-northeast-2`)
- 도구: Terraform `~> 1.16.4`, AWS provider `~> 6.66`, GitHub Actions(Terraform CI·Checkov)

## 무엇을 만들었나

구성은 VPC 3개와 Transit Gateway(TGW)입니다. 팀원은 VPN으로 DMZ에 들어오고 내부망의 웹서버에는 기본 설정에서 인터넷 경로가 없습니다(전자금융감독규정 제15조①3호). DMZ와 내부망 사이를 오가는 트래픽은 TGW의 검사 전·후 라우팅 테이블을 따라 검사망의 AWS Network Firewall을 반드시 지납니다.

```mermaid
flowchart LR
  user["팀원 PC<br/>OpenVPN 클라이언트"]
  subgraph DMZ["DMZ VPC 10.0.0.0/16"]
    vpn["VPN 서버"]
    gw["인터넷 게이트웨이<br/>NAT 게이트웨이(설치 모드 경로용)"]
  end
  tgw(("Transit Gateway"))
  subgraph INS["검사망 VPC 10.2.0.0/16"]
    nfw["AWS Network Firewall"]
  end
  subgraph INT["내부망 VPC 10.1.0.0/16"]
    alb["내부 ALB + AWS WAF"]
    web["웹서버<br/>DVWA·CNB 화면"]
    s3ep["S3 게이트웨이 엔드포인트"]
  end
  user -- "UDP 1194" --> vpn
  vpn --> tgw
  tgw -- "검사 전" --> nfw
  nfw -- "검사 후" --> tgw
  tgw --> alb
  alb -- "HTTPS 443" --> web
  web -. "승인 객체만 GetObject" .-> s3ep
```

네트워크·웹·데이터·코드 계층마다 막는 장치가 다릅니다.

| 계층 | 장치 | 하는 일 |
| --- | --- | --- |
| 네트워크(L3/L4) | Security Group·NACL | 웹서버는 HTTPS를 ALB에서만, SSH를 관리 VPN 대역에서만 받음 |
| 네트워크(L3/L4) | AWS Network Firewall | 기본 통행 규칙 외 차단, 공격 대역 TCP 시도 탐지(SID 1000101), 내부망→인터넷 차단(SID 1000201). SID 규칙은 `enable_firewall_detection_rules = true`일 때 연결 |
| 웹(L7) | AWS WAF | AWS 관리형 규칙(Common·SQLi·KnownBadInputs)과 로그인 시도 횟수 제한. KnownBadInputs는 항상 차단, 나머지는 `waf_rule_action_mode`(기본 BLOCK)를 따름 |
| 데이터 | S3 엔드포인트 정책 | tfvars에 적은 승인 객체의 `GetObject`만 허용 |
| 코드 | Checkov(GitHub Actions) | 취약한 Terraform 설정이 들어오면 CI 실패 |

로그는 공유 고객 관리형 KMS 키로 암호화하고 CloudWatch 로그 그룹은 30일 보관합니다. GuardDuty·Security Hub CSPM·IAM Access Analyzer는 변수로 켜고 끕니다. 로그와 알림은 아래처럼 흐릅니다.

```mermaid
flowchart LR
  logs["Network Firewall ALERT·FLOW<br/>WAF 로그<br/>VPC Flow Logs<br/>CloudTrail"]
  store["CloudWatch Logs·S3 로그 버킷"]
  mon["지표 필터·알람·대시보드"]
  sns["SNS"]
  lambda["Slack 알림 Lambda"]
  slack["Slack"]
  gd["GuardDuty<br/>심각도 7 이상"]
  eb["EventBridge"]
  logs --> store --> mon --> sns --> lambda --> slack
  gd --> eb --> lambda
```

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

## 공격 시나리오

| 번호 | 시도 | 결과를 만드는 곳 |
| --- | --- | --- |
| 1 | 포트 스캔(nmap) | Network Firewall 탐지 규칙의 이름 있는 alert(SID 1000101) |
| 2 | SSH·로그인 무작위 대입(hydra) | 공격 대역 SSH는 Network Firewall이 drop(Security Group·NACL도 관리 대역만 허용), 웹 로그인은 WAF 횟수 제한 |
| 3 | SQLi·XSS(sqlmap, 브라우저) | WAF 관리형 규칙이 403으로 차단, Web ACL 연결 전후 화면 비교 |
| 4 | 취약한 IaC 코드 push | GitHub Actions의 Checkov가 빌드 실패 |
| 5 | 내부망 웹서버의 외부 직접 접근(망간 통제) | 인터넷 경로 없음, S3는 승인 객체만 읽기 |
| 6 | 계좌·주민번호 자리 노출 시도(데이터 보호 통제) | WAF가 같은 SQLi 요청을 403으로 차단 |
| 7 | 내부망에 인터넷 경로를 일부러 열기 | 경로를 열어도 Security Group이 나가는 연결을 거부(REJECT). Network Firewall SID 1000201은 그다음 선으로 둠 |
| 8 | VPN에서 웹서버 사설 IP로 직접 접속(ALB 우회) | 웹서버 Security Group이 ALB에서 온 HTTPS만 받아 거부 |

웹서버의 데이터는 모두 합성 데이터이고 웹앱은 공격 실습용으로 일부러 취약하게 만든 DVWA(보안 수준 low)입니다.

## 저장소 구조

```text
.
├── terraform/
│   ├── main.tf                  모듈 연결
│   ├── encryption.tf            공유 고객 관리형 KMS 키
│   ├── backend.tf               S3 state backend
│   ├── demo.tfvars.example      배포용 변수 예시
│   ├── keys/                    웹서버 SSH 공개키
│   └── modules/
│       ├── demilitarized_zone/  DMZ VPC, VPN 서버, 인터넷 게이트웨이, 설치 모드용 NAT 게이트웨이
│       ├── internal_network/    내부망 VPC, 내부 ALB, WAF, 웹서버, S3 엔드포인트
│       ├── inspection_network/  검사망 VPC, Network Firewall과 규칙
│       ├── transit_gateway/     VPC 3개 연결, 검사 전·후 라우팅
│       ├── logging/             CloudTrail, VPC Flow Logs, 방화벽·WAF 로그
│       ├── security_monitoring/ 지표 필터, 알람, 대시보드
│       ├── alerting/            Slack 알림 Lambda
│       └── detection/           GuardDuty, Security Hub CSPM, Access Analyzer
├── scripts/
│   ├── vpn/                     OpenVPN 설치 틀과 절차
│   └── web/                     웹앱 설치, 골든 AMI 빌드, 합성 데이터
├── docs/                        Terraform 밖에서 준비하는 절차
├── .agents/skills/              팀 작업 스킬(PR 작성, 방화벽 검증, Checkov 예외)
└── .github/workflows/           Terraform CI
```

## 직접 배포하려면

아직 명령 한 번으로 끝나지는 않습니다. Terraform이 만들지 않는 준비물은 ACM 인증서, Slack 웹훅 SSM 파라미터, 승인 S3 객체, 웹서버 골든 AMI, VPN 인증서, tfvars입니다. 이 준비물을 먼저 손으로 갖춘 뒤 아래 순서대로 apply합니다.

1. Terraform `~> 1.16.4`와 AWS CLI를 준비하고 서울 리전에서 작업할 AWS 계정에 로그인합니다.
2. `terraform/backend.tf`는 팀 계정의 state 버킷을 가리킵니다. 다른 계정에서는 `bucket`을 자기 계정의 버킷으로 바꿉니다.
3. [시연 환경 재현 준비물](docs/demo-prerequisites.md)을 위에서부터 따라 준비물과 tfvars를 만듭니다.
4. 같은 tfvars 파일 하나로 plan과 apply를 실행합니다.

   ```bash
   terraform -chdir=terraform init
   terraform -chdir=terraform plan -var-file="$HOME/cnb-demo.tfvars"
   terraform -chdir=terraform apply -var-file="$HOME/cnb-demo.tfvars"
   ```

5. apply가 끝나면 [VPN 문서](scripts/vpn/README.md)로 사람별 접속 파일을 생성하고 [웹앱 문서](scripts/web/README.md)로 웹서버를 준비합니다.
6. 끝나면 같은 tfvars로 `terraform destroy`를 실행합니다. 각 문서의 정리 절에 적힌 Terraform 밖 자원도 지웁니다.

`terraform/keys/cnb-web-server.pub`는 팀이 쓴 웹서버 SSH 공개키이므로 웹서버에 SSH로 들어가려면 자기 키로 바꿔야 합니다.

## 문서

| 문서 | 내용 |
| --- | --- |
| [docs/demo-prerequisites.md](docs/demo-prerequisites.md) | Terraform 밖 준비물 전체 순서와 tfvars 값 |
| [docs/alb-https-certificate.md](docs/alb-https-certificate.md) | 내부 ALB용 자체 서명 인증서를 ACM에 가져오기 |
| [docs/detection-setup.md](docs/detection-setup.md) | GuardDuty·Security Hub CSPM·Access Analyzer 활성화와 확인 |
| [scripts/vpn/README.md](scripts/vpn/README.md) | VPN 인증서 발급, 서버 설정, 접속·거부 확인 |
| [scripts/web/README.md](scripts/web/README.md) | 골든 AMI 빌드, 웹앱 설치, 합성 데이터 시딩 |
| [프로젝트 WBS 안내](https://claude.ai/artifact/Dn9XJoDdU8dCAWehhLvCzT) | 업무 분담과 일정 |

## 검증

PR마다 GitHub Actions의 Terraform CI가 `fmt -check`, `init -backend=false`, `validate`, Checkov 보안 검사, Slack 알림 Lambda 단위 테스트를 실행합니다. CI는 `plan`을 실행하지 않으므로 실제 AWS 반영 여부는 배포 담당자의 plan·apply 결과로 확인합니다.

## 한계

- DMZ와 검사망의 서브넷은 가용 영역 하나(`ap-northeast-2a`)에만 있습니다. 내부망만 `ap-northeast-2a`와 `ap-northeast-2c`에 나뉘어 있습니다.
- 내부 ALB는 자체 서명 인증서를 써서 브라우저에 경고가 뜹니다.
- 위 준비물 여섯 가지는 아직 수동입니다.
