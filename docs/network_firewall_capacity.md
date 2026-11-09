# Network Firewall 규칙 그룹 용량과 4.1 인계

## 용량 산정

아래 100은 3.5 구현 제안이다. 팀의 확정값으로 간주하지 말고 배포 전 4.1 담당자와 검토한다.

| 그룹 | 파일 | 운영 규칙 수 | 설치 모드 규칙 수 | capacity | 정책 우선순위 |
|---|---|---:|---:|---:|---:|
| 기본 통행 | rules/base.rules.tftpl | 2 | 4 | 100 | 100 |
| 탐지·차단 | rules/detection.rules | 2 | 2 | 100 | 200 |

Stateful 그룹은 예상되는 규칙 수를 기준으로 용량을 산정한다. 기본 그룹은 현재 최대 4개에서 96개, 탐지 그룹은 2개에서 98개의 여유를 둔다. 탐지 연결 시 정책 예약 용량은 총 200이고, 미연결 시에는 기본 그룹의 100이다. 규칙 그룹 두 개는 연결 여부와 관계없이 생성한다.

capacity는 생성 후 변경할 수 없으므로 변경이 필요하면 그룹 교체와 보호 설정을 포함한 배포 절차를 검토한다. 출처: [AWS 규칙 그룹 용량 안내](https://docs.aws.amazon.com/network-firewall/latest/developerguide/nwfw-rule-group-capacity.html).

## 규칙 평가

- 정책과 두 그룹 모두 STRICT_ORDER다.
- 기본 통행은 VPN → 내부망 TCP 80, 관리 VPN → 웹서버 대역 TCP 22다.
- 설치 통행은 install_mode=true일 때 웹서버 대역 → 인터넷 TCP 80·443만 추가한다.
- scenario7_route는 설치 허용 규칙을 켜지 않는다.
- 탐지 그룹 참조는 enable_firewall_detection_rules로 전환한다. 꺼도 기본 drop_strict·alert_strict는 유지된다.
- HOME_NET은 DMZ·내부망이고 VPN은 포함하지 않는다. INTERNET_NET은 DMZ·내부망·검사망·VPN을 제외한다.
- pass에 해당하는 TCP 연결은 후속 탐지 그룹의 검사 대상이 되지 않는다. 정상 허용된 HTTP의 SQLi·XSS 검사는 WAF가 맡는다.

## 4.1 인계

- base.rules.tftpl: 정책표 NF04·NF05·NF06·NF07에 맞춰 SID 1000102, 1000103, 1000801, 1000802를 사용한다.
- detection.rules: 정책표 NF03·NF09에 맞춰 SID 1000101, 1000201을 사용한다. 공격 VPN의 내부망 TCP 시도를 기록하며, 최종 공격 대응 규칙과 오탐 튜닝은 4.1에서 보완한다.
- 방화벽 본체·정책·두 규칙 그룹은 기존 대칭형 고객 관리형 KMS 키를 필수 입력으로 받는다. PR #11 통합 전 AWS plan에는 실제 키 ARN 전달이 필요하다. 통합 후에는 encryption 모듈 출력을 직접 연결한다.
- 배포 전 키 정책과 실행 주체의 kms:CreateGrant·키 사용 권한을 확인한다. 키를 비활성화하거나 사용 권한을 회수하면 방화벽 동작에 영향을 줄 수 있으므로 3.3 담당자와 관리 절차를 맞춘다.
- 초기 alert는 공격 유형을 판별하지 않는다. 기본 pass에 해당하지 않은 공격 VPN 대역(10.8.1.0/24)의 내부망 TCP 시도를 기록하며, 최종 시나리오별 탐지와 오탐 튜닝은 4.1에서 수행한다.
- alert 기록과 blocked 기록을 구분한다. PR #9의 blocked 지표에 alert가 곧바로 집계된다고 가정하지 않는다. 실제 로그로 지표 필터와 SID를 맞춘다.
- 운영·설치 모드의 규칙 템플릿, 탐지 참조 on/off, AWS의 규칙 문법 수락, 정상 통신·차단·로그 기록을 각각 검증해야 한다.
- 로그 그룹과 전달 권한은 PR #9에서 생성한다. 이 모듈에서 중복 생성하지 않는다. 현재 main에는 해당 모듈이 없어 로깅 설정은 미연결이다.
- 로그 입력 객체가 연결되면 ALERT·FLOW 전송 설정이 생성된다. 그룹 생성과 전달 정책 준비가 완료되는 순서도 통합 시 확인한다.
- 단일 AZ(2a) 구성으로 고가용성 방화벽 구성은 아니다. 다른 AZ의 내부망 트래픽도 기존 TGW 설계를 통해 2a 검사망을 이용한다.
- 방화벽 삭제·정책 교체·서브넷 변경 보호를 활성화했다. 실습 종료 시 지정 관리자가 먼저 필요한 보호 설정을 해제한 후 정리한다.

## 현재 검증 범위

Terraform 1.16.4와 AWS provider 6.66.0 환경에서 terraform fmt, 백엔드 연결을 제외한 terraform init, terraform validate, git diff --check를 통과했다. GitHub CI와 Checkov 결과는 PR 생성 후 확인한다. validate 통과만으로 Suricata 규칙의 AWS 수락이나 실제 통신 성공을 보장하지 않는다.

현재 로그 입력은 null이므로 기본 구성의 plan에는 로깅 리소스가 나타나지 않는다. WBS 3.5 완료 조건을 충족하려면 PR #9 통합 후 두 로그 목적지를 연결한 plan까지 확인해야 한다. AWS plan·apply·통신 시험은 아직 수행하지 않았다.
