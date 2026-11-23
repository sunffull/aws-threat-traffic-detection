---
name: verify-network-firewall
description: CNB Network Firewall의 로컬 Terraform 검증과 명시적으로 요청된 AWS plan·시연 점검을 수행하고 근거와 미검증 범위를 기록한다. 일반 코드 설명이나 변경·배포 권한을 부여하는 용도로 사용하지 않는다.
---

# Network Firewall 검증과 시연 인계

## 대상과 실행 범위

검사망 방화벽 변경의 검증, 배포 전 plan 점검, 시연 증빙 확인 요청에 적용한다. 기본 실행 범위는 로컬 정적 검증이다. 이 스킬 호출만으로 AWS apply·destroy, 키 권한 변경, 보호 해제, 시험 예외 개방, 메시지 발송을 승인받은 것으로 해석하지 않는다.

현재 체크아웃과 사용자 요청을 먼저 확인한다. 사용자 변경은 보존하고, 실행하지 않은 단계는 미실행으로 남긴다. 이 문서의 경로가 사라졌다면 최신 모듈 구성을 확인한 뒤 점검 대상을 조정한다.

## 코드의 책임 경계

- `terraform/modules/inspection_network/firewall.tf`: 방화벽, 정책, 두 STATEFUL 그룹, 엔드포인트 조회
- `terraform/modules/inspection_network/routing.tf`: TGW 서브넷 → 방화벽, 방화벽 서브넷 → TGW
- `terraform/modules/inspection_network/rules/`: 기본 통행 템플릿과 탐지·차단 규칙
- `terraform/modules/logging/network_firewall.tf`: ALERT·FLOW 전송 설정
- `terraform/modules/logging/log_groups.tf`: 목적지 그룹, 암호화, 보존 기간과 전달 권한
- `terraform/modules/security_monitoring/metric_filters.tf`: blocked 및 SID별 지표
- `terraform/encryption.tf`: 공유 고객 관리형 KMS 키

용량 산정과 운영 인계 기준은 [Drive 산출물](https://docs.google.com/document/d/1tJYNVWmiVLO4h1p0uw_OG0XSnSzFNWG35j6F6zhnLtI/edit)을 확인한다. 문서와 코드가 다르면 임의로 덮어쓰지 말고 차이를 보고한다.

## 로컬 정적 검증

저장소 최상위에서 실행한다. Terraform·provider 버전은 `versions.tf`, 잠금 파일과 CI 정의를 기준으로 한다.

```powershell
git status --short
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false -lockfile=readonly
terraform -chdir=terraform validate -no-color
git diff --check
```

fmt 실패 시 사용자가 코드 수정을 요청한 범위에서만 정리한다. init·provider 다운로드 실패는 구성 실패와 구분한다. 잠금 파일을 임의 갱신하거나 Checkov를 전역 제외하지 않는다. 실패 시 후속 단계의 결과를 추정하지 않는다.

코드와 렌더링된 규칙에서 다음 의도를 확인한다.

- 정책·그룹의 STRICT_ORDER, 기본 통행 100 → 탐지 200
- stateless 기본·fragment의 forward_to_sfe, stateful 기본 drop_strict·alert_strict
- HOME_NET에서 VPN 제외, INTERNET_NET에서 DMZ·내부망·검사망·VPN 제외
- 기본 통행은 탐지 그룹 스위치와 무관하게 유지
- 설치 PASS는 install_mode만 제어하며 scenario7_route만으로 추가되지 않음
- root → logging의 방화벽 ARN 연결, ALERT·FLOW 목적지와 전달 정책 의존성
- 공유 고객 관리형 키 연결 및 규칙 그룹 용량

CI 결과는 최신 PR head와 실행 SHA가 같은지 확인한다. 이전 커밋의 성공을 최신 결과로 보고하지 않는다. Checkov 실패는 정확한 검사 ID·리소스·원인을 기록하고, 설정 오류는 코드 수정으로 처리한다.

## AWS plan 점검 — 요청된 경우에만

사용할 계정·리전·공유 backend와 현재 인증 주체를 확인한다. AWS 접근이 없으면 자격증명을 새로 만들거나 다른 계정으로 대체하지 않는다. backend=false 초기화와 실제 공유 backend 검증은 별개다.

기존 인증과 팀의 공유 backend를 사용하도록 명시된 경우 다음 명령을 적용할 수 있다.

```powershell
aws sts get-caller-identity
terraform -chdir=terraform init -reconfigure -input=false -lockfile=readonly
terraform -chdir=terraform plan -input=false
```

인증 정보·state·저장된 plan·서명 URL 원문은 저장소나 보고서에 넣지 않는다. 잠금 실패가 나면 임의로 force-unlock 하거나 backend를 교체하지 않는다.

plan에서 다음을 확인한다.

- 방화벽·정책·두 규칙 그룹, 동일 AZ 엔드포인트와 왕복 경로
- logging 모듈의 ALERT·FLOW 설정이 실제 생성·유지되는지
- 기존 배포 주소가 있다면 moved 선언과 삭제·교체 여부
- 설치 on/off, 탐지 on/off, route-only 상태에서 의도한 차이만 발생하는지

설치·탐지 옵션 비교는 사용자가 요청한 plan 범위에서만 수행하며 apply하지 않는다. Suricata 규칙을 AWS가 수락하는지는 plan·validate로 확인할 수 없다고 명시한다.

## 배포 후 시연 점검 — 별도 승인 범위

apply는 팀이 지정한 배포 담당자의 명시적 요청과 권한이 있을 때만 수행한다. 이미 배포됐다는 사실만으로 재배포하거나 보호를 해제하지 않는다.

1. apply 직후 규칙 그룹 생성 성공과 방화벽 상태를 확인한다. AWS의 규칙 문법 오류는 원문과 대상 그룹을 기록한다.
2. 정상 웹·관리 SSH를 대조한 뒤, 승인된 시험 출발지·목적지·명령으로 공격 시도를 확인한다.
3. 설치·탐지 스위치를 바꾸는 시험은 승인된 범위에서 수행한다. 기본 DROP은 탐지 그룹을 꺼도 유지되므로 성공→차단 전환을 전제로 삼지 않는다.
4. 실제 ALERT·FLOW 수신, 시각·주소·포트·SID·action과 관제 지표를 대조한다. 기본 로그 이름은 /cnb/nfw-alert와 /cnb/nfw-flow이며 실제 설정값을 우선한다.
5. 시험용 변경을 했다면 승인된 원래 설정으로 복구하고 정상 통신을 재확인한다. 원래 상태를 모르면 추측해서 복구하지 않는다.

판정 시 다음 제한을 지킨다.

- SG·NACL이 앞에서 차단한 요청을 NFW 차단 증빙으로 기록하지 않는다. VPC Flow Logs의 REJECT만으로 SG와 NACL을 단정하지 않는다.
- TCP PASS 흐름의 내용 검사를 입증했다고 설명하지 않는다. 웹 공격 검사는 WAF 로그와 구분한다.
- NF03 ALERT를 blocked 횟수에 포함하지 않는다. 기본 DROP과 NF09 DROP, SID별 지표의 대응은 실제 로그로 확인한다.
- S3 Gateway 요청은 NFW 경유 시험과 구분한다. 내부망에서 S3에 접근했다는 이유로 NFW 로그를 기대하지 않는다.

## 결과 기록

대상 브랜치·SHA·도구 버전, 실행한 단계와 결과, 오류·리소스 주소·관련 로그의 비밀값 없는 근거, 미실행 단계와 이유를 보고한다. 다음을 분리한다.

- 로컬 구성 검증
- 최신 원격 CI·Checkov
- 실제 AWS plan
- apply와 AWS 규칙 수락
- 실제 통신·차단·로그·지표

정적 검증 통과를 배포·통신 성공으로 표현하지 않는다. 비용·용량·단일 AZ·보호 설정의 한계는 관련 변경이나 시연 판정에 영향을 줄 때만 함께 기록한다.
