# AWS Threat Traffic Detection

![AWS 서울 리전](https://img.shields.io/badge/AWS-ap--northeast--2-232F3E)
![Terraform](https://img.shields.io/badge/Terraform-1.16.4-7B42BC)
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-Checkov-0969DA)

**AWS 기반 금융 인프라 망분리 및 악성 트래픽 탐지·차단 시스템**

[시스템 아키텍처](#시스템-아키텍처) · [위협 탐지 및 모니터링](#위협-탐지-및-모니터링) · [공격 시나리오 및 검증](#공격-시나리오-및-검증) · [시연 환경 구축 및 검증](#시연-환경-구축-및-검증)

## 프로젝트 개요

가상 은행 CNB의 웹 서비스를 AWS에 구축하고, 내부망으로 들어오는 악성 트래픽을 공격 유형별로 탐지·차단하는 과정을 검증합니다.

[전자금융감독규정 제15조 제1항 제3호](https://www.law.go.kr/LSW/admRulLsInfoP.do?admRulId=21828&efYd=0)의 망분리 원칙을 참고해 세 개의 VPC로 DMZ·검사망·내부망을 논리적으로 분리했습니다. AWS Network Firewall은 망간 트래픽을, AWS WAF는 내부 로드 밸런서로 들어오는 웹 요청을 검사합니다.

망간 통신, 웹 공격, 데이터 접근, 인프라 코드를 다루는 8개 검증 시나리오를 구성했습니다. 공격 시에는 로그와 Slack 알림을 통해 요청 경로와 차단 지점을 확인합니다.

## 기술 스택

| 영역 | 사용 기술 |
| --- | --- |
| 인프라 | AWS 서울 리전(`ap-northeast-2`), Terraform `~> 1.16.4` · AWS provider `~> 6.66`, S3 원격 상태 저장소 |
| 네트워크·접근 통제 | VPC, Transit Gateway, OpenVPN, Network Firewall, ALB, AWS WAF |
| 웹 실습 환경 | Ubuntu, Apache, PHP, MariaDB, DVWA |
| 모니터링·알림 | CloudWatch, CloudTrail, GuardDuty, EventBridge, SNS, Lambda, Slack |
| 코드 검증 | GitHub Actions, Checkov, Python unittest |

## 시스템 아키텍처

아래 그림은 [시연 단계별 설정](#시연-단계별-설정)에 따라 방화벽 추가 탐지 규칙과 WAF를 활성화한 뒤의 **요청 경로와 차단 지점**입니다. 보라색 상자 두 개는 하나의 Transit Gateway(TGW)가 검사 전후에 수행하는 라우팅을 나타냅니다.

VPN 사용자는 인터넷 게이트웨이(IGW)를 통해 DMZ의 OpenVPN 서버에 접속합니다. 검사망을 통과한 뒤에는 접속 방식에 따라 경로가 나뉩니다.

- **HTTPS(443)** — 내부 Application Load Balancer(ALB)에서 AWS WAF의 검사를 거칩니다. 웹서버 사설 IP로 직접 보낸 HTTPS 요청은 웹서버 보안 그룹이 거부합니다.
- **SSH(22) · 점선** — 관리 대역에서는 ALB를 거치지 않고 웹서버 사설 IP로 직접 접속합니다. 로그인하려면 SSH 개인키가 필요합니다.

그림의 **빨간색 상자**는 각 보안 계층에서 요청을 차단한 결과입니다.

```mermaid
flowchart TB
    PC["팀원 PC · VPN 인증서"]
    subgraph DMZ["DMZ VPC · 10.0.0.0/16"]
        VPN["OpenVPN 서버(EC2)<br/>사용자별 고정 VPN IP 할당"]
    end
    PRE["TGW · 검사 전 라우팅"]
    subgraph INS["검사망 VPC · 10.2.0.0/16"]
        direction LR
        FW["AWS Network Firewall"] -->|공격 실습 대역 SSH 등| DROP["미허용 트래픽 차단<br/>DROP"]
    end
    POST["TGW · 검사 후 라우팅"]
    subgraph APP["내부망 VPC · 10.1.0.0/16"]
        ALB["내부 ALB · AWS WAF"]
        ALB -->|WAF 차단| BLOCK["HTTP 403"]
        DIRECT["직접 접속 시도<br/>웹서버 보안 그룹"]
        WEB["웹서버(EC2)<br/>CNB 웹앱 · MariaDB"]
        ALB -->|허용 · HTTPS 443| WEB
        DIRECT -.->|관리 대역 SSH 22| WEB
        DIRECT -->|직접 HTTPS 443| DENY["보안 그룹 접근 거부"]
    end
    PC -->|IGW · UDP 1194| DMZ
    DMZ --> PRE --> INS -->|허용| POST
    POST -->|HTTPS 443| ALB
    POST -->|웹서버 사설 IP| DIRECT

    classDef resource fill:#ffffff,stroke:#64748b,color:#0f172a
    classDef route fill:#ede9fe,stroke:#8b5cf6,color:#4c1d95
    classDef reject fill:#fef2f2,stroke:#dc2626,color:#991b1b
    class DROP,BLOCK,DENY reject
    class PC,VPN,FW,ALB,DIRECT,WEB resource
    class PRE,POST route
    style DMZ fill:#eff6ff,stroke:#3b82f6,color:#1e40af
    style INS fill:#fffbeb,stroke:#d97706,color:#92400e
    style APP fill:#ecfdf5,stroke:#059669,color:#065f46
```

### 요청이 차단되는 지점

| 요청 예시 | 차단 지점 | 결과 |
| --- | --- | --- |
| 공격 실습 대역에서 웹서버로 SSH 접속 | 검사망 · AWS Network Firewall | SID `1000101`로 시도 기록, 기본 정책으로 `DROP` |
| 내부 ALB로 보낸 요청이 차단 규칙에 일치 | 내부망 · AWS WAF | HTTP 403 응답 |
| VPN 사용자가 웹서버 사설 IP로 직접 HTTPS 접속 | 내부망 · 웹서버 보안 그룹 | 연결 거부 |

### Transit Gateway를 사용한 이유

AWS Transit Gateway(TGW)로 세 VPC를 연결해 DMZ와 내부망 사이의 요청과 응답이 모두 검사망을 거치도록 구성했습니다.

- **중앙집중식 보안 관리** — 검사망의 AWS Network Firewall에서 망간 통신의 허용·차단 규칙을 한곳에서 관리하고, 양방향 트래픽의 검사 결과를 확인합니다.
- **VPC 확장성** — 새 VPC를 TGW에 연결하고 왕복 경로와 보안 규칙을 추가하면, VPC마다 방화벽을 따로 배포하지 않고 기존 검사망을 공유할 수 있습니다.

#### VPN 요청과 응답의 검사 경로

그림의 ‘검사 전’과 ‘검사 후’는 하나의 TGW에 구성한 두 라우팅 테이블입니다. 요청과 응답 모두 두 단계를 거칩니다.

| 방향 | 검사 전 라우팅 | 검사 후 라우팅 |
| --- | --- | --- |
| 요청 | DMZ → 검사망 | 검사망 → 내부망 VPC(`10.1.0.0/16`) |
| 응답 | 내부망 → 검사망 | 검사망 → DMZ VPC → OpenVPN 서버 → VPN 사용자(`10.8.0.0/16`) |

- **대칭 라우팅** — 검사망 라우팅과 TGW의 Appliance Mode를 설정해 같은 연결의 요청과 응답이 동일한 방화벽 엔드포인트를 지나도록 했습니다.
- **VPN 사용자 IP 보존** — OpenVPN이 출발지 IP를 변환하지 않아 방화벽에서 관리 대역과 공격 실습 대역을 구분할 수 있습니다. VPN 사용자 대역은 DMZ 대역(`10.0.0.0/16`) 밖에 있으므로 TGW에 응답을 DMZ로 보내는 정적 경로를 추가했습니다.

## 보안 설계 및 접근 통제

### VPN 사용자와 웹 요청

OpenVPN은 팀원별 인증서를 기반으로 고정 VPN IP를 할당하여 관리 대역과 공격 실습 대역을 구분합니다.

분할 터널링(Split Tunneling)을 적용하여 내부망(`10.1.0.0/16`)으로 향하는 트래픽만 VPN을 거치도록 구성했습니다. 일반 인터넷 접속은 팀원 PC의 기존 네트워크를 이용합니다. 실습 환경의 제약으로 관리 단말기의 물리적 망분리는 구현 범위에서 제외했습니다.

| VPN 대역 | 내부 ALB HTTPS | 웹서버 SSH | 웹서버 직접 HTTPS |
| --- | --- | --- | --- |
| 관리 `10.8.0.0/24` | 허용 | SSH 키로 접속 | 거부 |
| 공격 실습 `10.8.1.0/24` | 허용 | 거부 | 거부 |

#### 보안 계층별 역할

- **AWS Network Firewall** — 공격 실습 대역에서 내부망으로 TCP 연결을 시도하면 기본 허용 규칙을 먼저 확인합니다. 웹서버 SSH처럼 허용되지 않은 연결은 기본 `DROP` 정책이 차단합니다. 추가 탐지 규칙을 켜면 해당 시도가 SID `1000101`로 ALERT 로그에 남습니다.
- **네트워크 ACL 및 보안 그룹** — 서브넷 ACL과 웹서버 보안 그룹은 웹서버의 SSH 접속을 관리 대역으로 제한합니다. 웹서버 보안 그룹은 내부 ALB의 보안 그룹에서 오는 HTTPS 트래픽만 허용하므로 VPN 사용자는 웹서버의 사설 IP로 직접 HTTPS 연결을 할 수 없습니다.
- **AWS WAF** — 내부 ALB에 연결한 WAF는 AWS 관리형 규칙(Common, SQLi, KnownBadInputs)으로 XSS, SQL 인젝션 등 웹 공격을 탐지·차단합니다. 무작위 대입 공격을 줄이기 위해 `/login.php`로 끝나는 경로의 POST 요청을 IP별로 집계합니다. 기본 제한 기준은 로그인 성공 여부와 관계없이 60초당 10회입니다.
- **WAF 오탐 점검** — `COUNT` 모드에서는 Common, SQLi, 로그인 요청 제한 규칙에 일치한 요청을 차단하지 않고 집계해 정상 요청이 포함되는지 확인합니다. 이때도 KnownBadInputs 규칙에 해당하는 요청은 차단합니다.

### 내부망 외부 통신과 데이터 보호

웹서버(EC2)에는 공인 IP가 없습니다. 패키지와 DVWA는 별도 빌드 환경에서 골든 AMI에 미리 설치하므로 평소에는 인터넷 기본 경로가 필요 없습니다. 합성 고객 데이터는 웹서버의 MariaDB에 두고, S3 접근 실습에는 별도 공지 파일을 사용합니다.

<details>
<summary>승인된 S3 객체와 인터넷 목적지의 처리 경로 보기</summary>

```mermaid
flowchart TD
    WEB["내부 웹서버(EC2)"] -->|S3 HTTPS| EP["S3 게이트웨이 엔드포인트"]
    EP -->|승인된 객체 읽기| READ["GetObject 허용"]
    EP -->|그 외| DENY["정책으로 거부"]
    WEB -->|일반 인터넷| MODE{"운영 설정"}
    MODE -->|기본| NONE["기본 경로 없음"]
    MODE -->|시나리오 7| SG["경로만 추가<br/>송신 보안 그룹에서 거부"]
    MODE -->|설치 모드| FW["HTTP·HTTPS 임시 허용<br/>TGW → 방화벽 → TGW"]
    FW --> NAT["DMZ NAT 게이트웨이<br/>→ 인터넷 게이트웨이"]
    NAT --> NET["패키지 저장소"]
    classDef reject fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    classDef allow fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    class NONE,SG,DENY reject
    class READ allow
```

</details>

- S3 엔드포인트 정책은 `s3_read_object_arns`에 등록한 객체의 `GetObject`만 허용합니다. 목록이 비어 있으면 모든 S3 요청을 거부합니다.
- `scenario7_route`만 켜면 인터넷 경로가 생겨도 송신 보안 그룹이 연결을 거부합니다. 추가 규칙의 SID `1000201`은 방화벽까지 도달한 내부망의 인터넷 송신을 차단합니다.
- `install_mode`는 골든 AMI를 쓸 수 없을 때만 사용합니다. 설치가 끝나면 `false`로 되돌려 임시 경로와 HTTP·HTTPS 허용 규칙을 제거합니다.

고객 관리형 KMS 키로 VPN·웹서버의 루트 볼륨, CloudWatch 로그 그룹과 CloudTrail·Config 기록을 암호화합니다.

## 위협 탐지 및 모니터링

방화벽 알림은 **CloudWatch 알람이 `ALARM` 상태로 전환될 때** 전송합니다. GuardDuty는 심각도 7 이상의 탐지 결과를 EventBridge로 전달합니다. 두 경로 모두 알림용 Lambda를 호출합니다.

```mermaid
flowchart TD
    WAF["WAF 요청 로그"] --> LOG["CloudWatch Logs<br/>지표 필터"]
    NFW["Network Firewall<br/>ALERT 로그"] --> LOG
    LOG --> DASH["대시보드<br/>차단률 · 시나리오별 추이"]
    LOG --> ALARM["CloudWatch 알람<br/>1분 단위 평가"]
    ALARM -->|ALARM 전환| SNS["SNS"]
    GD["GuardDuty"] -->|심각도 7 이상| EB["EventBridge"]
    SNS --> FN["알림 Lambda"]
    EB --> FN
    SSM["SSM Parameter Store"] -. 웹훅 주소 .-> FN
    FN --> SLACK["Slack 보안 알림"]
    classDef event fill:#fef3c7,stroke:#b45309,color:#78350f
    classDef notify fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    class WAF,NFW,GD event
    class FN,SLACK notify
```

| CloudWatch 알람 | 기본 임계값 |
| --- | --- |
| WAF 차단 | 1분간 1건 이상 |
| Network Firewall 탐지 | 1분간 1건 이상 |
| Network Firewall 차단 | 1분간 5건 이상 |

방화벽 알람을 받으면 Lambda가 최근 5분의 관련 로그를 조회해 규칙, 출발지 IP, 목적지 IP 또는 요청 경로를 요약합니다. 같은 알람이 `ALARM` 상태를 유지하는 동안에는 건별로 다시 보내지 않습니다.

**조사용 기록**도 별도로 남깁니다. CloudWatch Logs는 WAF와 방화벽 ALERT 외에도 Network Firewall FLOW, 세 VPC의 Flow Logs, OpenVPN 서버 로그, CloudTrail 관리 이벤트를 30일간 보관합니다. CloudTrail 관리 이벤트는 S3에도 저장합니다. AWS Config를 켜면 같은 버킷의 `config/` 경로에 구성 이력을 저장합니다.

관리형 탐지 서비스와 알림은 선택적으로 활성화합니다. GuardDuty를 사용할 때는 알림 Lambda도 켜야 합니다. 방화벽 알람을 받으려면 SNS 구독을 추가로 활성화합니다. Security Hub CSPM은 AWS Config를 기반으로 FSBP와 CIS 표준을 점검하고, IAM Access Analyzer는 계정 외부에 허용한 접근 권한을 분석합니다.

## 공격 시나리오 및 검증

아래 표는 시연 환경에서 확인할 **기대 결과와 판정 기준**입니다. 예를 들어 시나리오 3과 8은 모두 HTTPS 요청이지만, WAF에서 차단하면 HTTP 403 응답이 오고 웹서버 보안 그룹에서 거부하면 연결 자체가 성립하지 않습니다.

<details>
<summary>시나리오 8개와 방어 장치의 관계 보기</summary>

```mermaid
flowchart LR
    S1["01 포트 스캔"] --> F1["Network Firewall"] --> R1["탐지 · DROP"]
    S2["02 무작위 대입"] --> F2["Network Firewall"] --> R2A["SSH 차단"]
    S2 --> W2["AWS WAF"] --> R2B["웹 로그인 제한"]
    S3["03 SQLi · XSS"] --> W3["AWS WAF"] --> R3["HTTP 403"]
    S4["04 Terraform<br/>보안 설정 오류"] --> C4["Checkov"] --> R4["CI 실패"]
    S5["05 외부 통신"] --> T5["라우팅<br/>S3 정책"] --> R5["인터넷 차단<br/>승인 객체 읽기"]
    S6["06 합성 정보<br/>조회 시도"] --> W6["AWS WAF"] --> R6["HTTP 403"]
    S7["07 경로 추가"] --> G7["송신 보안 그룹"] --> R7["외부 연결 거부"]
    S8["08 ALB 우회"] --> G8["수신 보안 그룹"] --> R8["직접 HTTPS<br/>연결 거부"]

    classDef control fill:#dbeafe,stroke:#2563eb,color:#172554
    class F1,F2,W2,W3,C4,T5,W6,G7,G8 control
```

</details>

| 번호 | 시나리오 | 검증 대상 | 기대 결과 | 확인 방법 |
| --- | --- | --- | --- | --- |
| 01 | 포트 스캔(nmap) | Network Firewall | 미허용 TCP 시도 탐지 | ALERT 로그에서 SID `1000101`과 출발지 IP 확인 |
| 02 | SSH·로그인 무작위 대입(hydra) | Network Firewall·WAF | 공격 실습 대역 SSH 거부, 로그인 한도 초과 시 차단 | 관리 대역과 SSH 결과 비교, WAF의 `login-rate-limit` 확인 |
| 03 | SQLi·XSS | WAF 관리형 규칙 | 차단 대상 요청에 HTTP 403 반환 | Web ACL 연결 전후에 같은 요청의 응답과 WAF 로그 비교 |
| 04 | 취약한 Terraform 설정 | Checkov | 보안 검사 실패 | GitHub Actions에서 실패한 검사 ID와 리소스 확인 |
| 05 | 웹서버의 외부 접근 | 라우팅·S3 엔드포인트 | 일반 인터넷 접근 불가, 승인 객체 읽기 가능 | 기본 경로 유무와 서명 URL로 공지 파일을 읽은 결과 확인 |
| 06 | 합성 계좌·주민번호 필드 조회 시도 | WAF SQLi 규칙 | 데이터 조회 전에 요청 차단 | 웹앱 비교 절차로 연결 전 조회 화면과 연결 후 403 비교 |
| 07 | 인터넷 기본 경로만 추가 | 웹서버 송신 보안 그룹 | 경로가 있어도 외부 연결 거부 | 경로 추가 여부와 VPC Flow Logs의 `REJECT` 확인 |
| 08 | 웹서버 사설 IP로 ALB 우회 | 웹서버 수신 보안 그룹 | ALB 경유 HTTPS만 허용 | 같은 VPN에서 ALB DNS와 웹서버 사설 IP 접속 결과 비교 |

## CI 및 코드 보안 검사

[Terraform CI](.github/workflows/terraform-ci.yml)는 PR, `main` 브랜치 푸시 또는 수동 실행 시 두 작업을 수행합니다.

- **인프라 코드** — `terraform fmt -check -recursive`, 백엔드를 연결하지 않는 `init`, `validate`, Checkov 보안 검사를 실행합니다.
- **Slack 알림** — Lambda 단위 테스트를 실행합니다.

CI에는 `plan`과 `apply`가 포함되지 않습니다. 실제 AWS 리소스 변경과 트래픽 처리 결과는 배포 계획과 시연 로그에서 확인합니다.

## 저장소 구조

[`terraform/main.tf`](terraform/main.tf)에서 8개 인프라 모듈을 연결합니다. 주요 파일과 디렉터리는 다음과 같습니다.

```text
aws-threat-traffic-detection/
├── .agents/skills/                 # 방화벽 검증, Checkov 예외 관리, PR 작성 절차
├── .github/workflows/
│   └── terraform-ci.yml            # Terraform 보안 검사 및 Lambda 테스트
├── docs/                           # 배포 및 시연 준비 문서
├── LICENSE                         # CNB 팀이 작성한 코드와 문서의 MIT 라이선스
├── THIRD_PARTY_NOTICES.md          # DVWA 출처와 라이선스 적용 범위
├── scripts/
│   ├── vpn/                        # OpenVPN 설치 및 접속 확인
│   └── web/                        # 웹서버(EC2) 및 DVWA 구축
├── terraform/
│   ├── main.tf                     # 인프라 모듈 연결
│   ├── variables.tf                # 배포 변수
│   ├── demo.tfvars.example         # 시연용 변수 예시
│   ├── backend.tf                  # S3 원격 상태 관리
│   └── modules/
│       ├── demilitarized_zone/     # DMZ 및 VPN
│       ├── inspection_network/     # 검사망 및 방화벽
│       ├── internal_network/       # 내부망 및 웹 서비스
│       ├── transit_gateway/        # 망간 라우팅
│       ├── logging/                # 로그 수집
│       ├── security_monitoring/    # 지표, 알람 및 대시보드
│       ├── alerting/               # Slack 알림
│       └── detection/              # 관리형 위협 탐지
└── README.md
```

## 시연 환경 구축 및 검증

2026년 12월 3일 「보안시스템 운영과 활용」 과목 팀 시연에 이 환경을 사용했습니다. 실습용 웹앱은 보안 수준을 `low`로 설정한 DVWA이며, 고객 정보는 모두 합성 데이터입니다.

### 사전 요구사항

Terraform과 AWS CLI를 준비하고 대상 계정과 리전(`ap-northeast-2`)을 확인합니다. 팀 환경에서는 지정 배포 담당자가 공유 상태를 관리합니다. 다른 계정에서 재현한다면 초기화 전에 [S3 백엔드](terraform/backend.tf)의 버킷과 [웹서버 SSH 공개키](terraform/keys/cnb-web-server.pub)를 해당 환경에 맞게 교체합니다.

저장소 루트에서 `terraform -chdir=terraform init`으로 초기화합니다. VPN 개인 키와 접속 프로필, 웹훅 URL, 실제 `tfvars` 파일은 저장소 밖에 보관합니다.

### 배포 전 준비

| 단계 | 준비 절차 | 준비할 내용 |
| --- | --- | --- |
| 1 | [ALB용 HTTPS 인증서](docs/step1_alb-https-certificate.md) | ACM에서 유효한 인증서를 확인하고, 없으면 등록합니다. |
| 2 | [Slack 웹훅 등록](docs/step2_slack-webhook.md) | 웹훅 URL을 SSM에 저장하고 파라미터 이름을 기록합니다. |
| 3 | [시나리오 5 승인 객체 준비](docs/step3_s3-approved-object.md) | S3에 공지 파일을 올리고 객체 ARN을 기록합니다. |
| 4 | [웹서버 골든 AMI 준비](docs/step4_web-golden-ami.md) | 상태가 `available`인 이미지의 AMI ID를 기록합니다. |
| 5 | [VPN 인증서 발급](docs/step5_vpn-certificates.md) | 배포 전에는 1~3절에 따라 인증서와 서버 설치 파일을 준비합니다. |
| 6 | [관리형 탐지 서비스 설정](docs/step6_detection-setup.md) | 기존 서비스와 무료 체험 기간, 과금 조건을 확인하고 시연에 사용할 서비스와 알림을 선택합니다. |
| 7 | [배포용 Terraform 변수 설정](docs/step7_demo-tfvars.md) | 2~4단계에서 확보한 값과 6단계에서 선택한 설정을 `tfvars`에 반영하고 배포 계획을 검토합니다. |

### Terraform 배포

7단계에서 준비한 동일한 변수 파일을 배포부터 정리까지 사용합니다. 배포 담당자가 `plan`에서 생성·변경·삭제 대상을 검토한 뒤 `apply`를 실행합니다.

```bash
terraform -chdir=terraform plan -var-file="$HOME/cnb-demo.tfvars"
terraform -chdir=terraform apply -var-file="$HOME/cnb-demo.tfvars"
```

### 배포 후 확인

1. [5단계 4절](docs/step5_vpn-certificates.md#4-eip-확인과-사람별-ovpn-생성-승민-pc-apply-직후)에서 VPN 서버의 공인 IP로 개인별 `.ovpn` 파일을 만들고 [VPN 서버 설정](scripts/vpn/README.md)을 진행합니다.
2. [웹앱 설치](scripts/web/README.md) 절차에 따라 CNB 화면과 합성 데이터를 적용합니다. `/health.html`의 HTTP 200 응답과 VPN에서 내부 ALB를 통한 로그인을 확인합니다.
3. [6단계 확인 절](docs/step6_detection-setup.md#확인)에 따라 선택한 서비스의 탐지 결과와 Slack 수신을 점검합니다. GuardDuty 샘플은 실제 탐지 결과와 구분해 기록합니다.

### 시연 단계별 설정

[시연용 변수 예시](terraform/demo.tfvars.example)는 적용 전후를 비교하기 위해 **추가 탐지 규칙과 Web ACL 연결을 모두 끈 상태**로 시작합니다. 단계마다 같은 `tfvars`를 수정하고 변경 계획을 검토한 뒤 적용합니다.

| 시점 | 변경 사항 |
| --- | --- |
| 최초 배포 | `enable_firewall_detection_rules = false`, `enable_web_acl_association = false`로 시작합니다. Network Firewall 기본 통행 규칙과 기본 차단은 유지됩니다. |
| 방화벽 탐지(순서 10) | `enable_firewall_detection_rules = true`로 SID `1000101`, `1000201`을 연결합니다. |
| 웹 공격 차단(순서 11) | `enable_web_acl_association`을 `true`로 바꾸거나 해당 줄을 삭제합니다. 오탐 점검에 `COUNT`를 썼다면 차단 검증 전에 `waf_rule_action_mode`를 `BLOCK`으로 되돌립니다. |
| 인터넷 경로 검증(순서 19) | `install_mode = false`를 유지한 채 `scenario7_route`만 잠시 켭니다. 시나리오 7이 끝나면 다시 끄고 적용합니다. |

### 리소스 정리

1. [탐지 서비스 정리](docs/step6_detection-setup.md#정리) 절차를 따르고 로그와 시연 증빙의 보존 범위를 결정합니다. 삭제할 로그 버킷은 보존할 자료를 백업한 뒤 객체 버전과 삭제 마커까지 비웁니다.
2. [내부 ALB](terraform/modules/internal_network/alb.tf)의 `enable_deletion_protection`과 [Network Firewall](terraform/modules/inspection_network/firewall.tf)의 `delete_protection`은 켜져 있습니다. 삭제 대상의 보호 설정을 해제하는 변경을 먼저 검토하고 적용합니다.
3. 같은 변수 파일로 `terraform -chdir=terraform plan -destroy -var-file="$HOME/cnb-demo.tfvars"`를 검토한 뒤 `terraform -chdir=terraform destroy -var-file="$HOME/cnb-demo.tfvars"`를 실행합니다.
4. Terraform 밖에서 준비한 인증서, SSM 파라미터, S3 승인 객체, AMI·스냅샷, VPN 키와 프로필은 1~5단계 문서의 정리 절차에 따라 별도로 처리합니다.

## 한계 및 개선 방향

| 현재 제약 | 개선 방향 |
| --- | --- |
| DMZ·검사망은 가용 영역 2a에만 있고, 내부 ALB는 2a·2c에 걸쳐 있지만 웹서버(EC2)는 2a에 한 대입니다. | 가용 영역별 검사 경로와 웹서버를 추가하고 장애 시 왕복 경로를 검증합니다. |
| 내부 ALB의 자체 서명 인증서로 브라우저 경고가 발생합니다. | 팀이 관리하는 도메인과 클라이언트가 신뢰하는 인증서를 사용합니다. |
| 인증서, 이미지, 승인 객체 등 Terraform 외부 준비물이 있습니다. | 배포 전에 준비물의 존재와 유효성을 확인하는 검사를 자동화합니다. |

## 팀 구성 및 역할

**CNB(클라우드 맥주 아닙니다)** 팀의 VPN 대역 배정과 시연 역할입니다.

| 구분 | 팀원 | 시연 역할 |
| --- | --- | --- |
| 관리 대역 | 도승민(조장), 김해찬 | 내부망 관리 경로 확인. 팀 환경 배포와 SSH 접속 검증은 조장이 담당합니다. |
| 공격 실습 대역 | 김도훈, 김민우, 김세진 | 공격 실습과 접근 거부 확인. 김민우는 SSH 거부 시험, 김세진은 신뢰하지 않는 인증서로 접속하는 시험을 준비합니다. |

세부 업무 분담과 일정은 [프로젝트 WBS](https://claude.ai/artifact/Dn9XJoDdU8dCAWehhLvCzT)에서 확인할 수 있습니다.

## 저작권 및 라이선스

CNB 팀이 독립적으로 작성한 코드, 자동화 설정과 문서에는 [MIT 라이선스](LICENSE)를 적용합니다.

[DVWA](https://github.com/digininja/DVWA)를 기반으로 만든 웹앱 수정본(`scripts/web/branding/`, `scripts/web/dvwa-config.php`)에는 [GNU GPL 버전 3 이상](scripts/web/COPYING.txt)을 적용합니다. 원본 버전과 파일별 변경 내역은 [외부 소프트웨어 고지](THIRD_PARTY_NOTICES.md)에서 확인할 수 있습니다.
