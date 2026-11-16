# 검사망 Network Firewall 용량과 4.1·4.6 인계

## 모듈 배치와 상태 주소

협업 규칙에 따라 방화벽 본체·정책·규칙 그룹·엔드포인트 조회·로그 전송·라우팅은 모두 terraform/modules/inspection_network에서 관리한다. 별도 network_firewall 모듈은 사용하지 않는다.

- firewall.tf: 규칙 그룹·정책·방화벽, 대상 AZ의 엔드포인트 ID 조회
- routing.tf: 검사망 TGW 라우팅 테이블 → 방화벽, 방화벽 서브넷 → TGW
- firewall_logging.tf: ALERT·FLOW의 CloudWatch Logs 전송
- rules/base.rules.tftpl: 기본 통행과 설치 예외
- rules/detection.rules: 공격 VPN 시도 기록과 인터넷 송신 차단

기존 검사망의 VPC ID·TGW 서브넷 출력은 유지한다. 방화벽 모듈 연결만을 위해 추가했던 서브넷 ID·AZ·라우팅 테이블 ID 출력은 없애고 내부 리소스를 직접 참조한다. 인계용 출력은 module.inspection_network.firewall과 module.inspection_network.rule_groups다.

루트 moved.tf는 이전 module.network_firewall의 6개 리소스 주소를 검사망으로 연결한다. 기존 로그 전송의 count 인덱스 [0]도 새 주소로 이동한다. 이전 구성이 배포된 state가 있다면 실제 plan에서 이동으로 인식되는지 확인한다. 이 선언만으로 다른 속성 변경에 따른 교체까지 방지되는 것은 아니다. 이전 주소가 없는 새 배포에도 사용할 수 있다.

## 용량 산정

| 그룹 | 운영 규칙 수 | 설치 모드 규칙 수 | capacity | 정책 우선순위 |
|---|---:|---:|---:|---:|
| 기본 통행 | 2 | 4 | 100 | 100 |
| 탐지·차단 | 2 | 2 | 100 | 200 |

Stateful 그룹은 예상 규칙 수를 기준으로 산정한다. 현재 최대 규칙 수 대비 기본 그룹은 96개, 탐지 그룹은 98개의 여유를 둔다. 탐지 연결 시 정책 예약 용량은 200, 미연결 시 100이다. 그룹 두 개 자체는 항상 생성한다.

capacity=100과 단일 AZ 구성은 PR #15에서 3.3 담당자의 동의를 받은 값이다. 최종 규칙 추가 시 4.1 담당자가 사용 용량을 확인한다. capacity는 생성 후 늘릴 수 없으므로 초과 시 그룹 교체와 보호 설정을 검토한다. [AWS 용량 산정](https://docs.aws.amazon.com/network-firewall/latest/developerguide/nwfw-rule-group-capacity.html).

## 정책과 규칙

- 정책과 그룹 모두 STRICT_ORDER, 그룹 순서는 기본 100 → 탐지 200이다.
- stateless 기본·fragment 동작은 forward_to_sfe, stateful 기본은 drop_strict·alert_strict다.
- 기본 통행은 관리 VPN → 웹서버 TCP 22, VPN → 내부망 TCP 80이다.
- 설치 모드만 웹서버 → 인터넷 TCP 80·443 PASS를 추가한다. scenario7_route만 켜서는 추가하지 않는다.
- enable_firewall_detection_rules는 탐지 그룹 참조만 제어한다. false에서도 기본 통행·기본 거부는 유지된다.
- HOME_NET은 DMZ·내부망이며 VPN을 제외한다. INTERNET_NET은 DMZ·내부망·검사망·VPN을 제외한다.
- VPN·내부망·웹서버 대역은 기존 DMZ·내부망 모듈 출력에서 받고, 검사망 CIDR과 방화벽 서브넷·AZ·경로는 모듈 내부에서 직접 참조한다.
- TCP pass 흐름의 내용 검사는 후속 탐지 그룹에서 수행하지 않는다. 웹 요청의 SQLi·XSS 통제는 WAF가 담당한다.

| 정책표 | SID | 내용 |
|---|---:|---|
| NF03 | 1000101 | 공격 VPN의 내부망 TCP 시도 ALERT |
| NF04 | 1000102 | 관리 SSH PASS |
| NF05 | 1000103 | VPN HTTP PASS |
| NF06 | 1000801 | 설치 HTTP PASS |
| NF07 | 1000802 | 설치 HTTPS PASS |
| NF09 | 1000201 | 내부망 인터넷 송신 DROP |

초기 alert는 공격 유형을 판별하지 않는다. 기본 PASS에 해당하지 않고 NFW까지 도달한 공격 VPN 시도를 기록한다. 최종 서명과 오탐 튜닝은 4.1에서 수행한다.

## KMS와 로그 통합

루트 terraform/encryption.tf의 aws_kms_key.customer_managed.arn을 검사망에 직접 전달한다. 별도 루트 키 입력과 encryption 모듈 참조는 사용하지 않는다. PR #15의 3.3 담당자 리뷰에서 대칭형 키와 Infra-admin의 grant 생성 권한을 확인했다. 키 정책은 변경하지 않는다.

방화벽·정책·두 규칙 그룹은 CUSTOMER_KMS를 사용한다. 이는 로그 그룹 암호화나 TLS 복호화와 별개다. 키를 비활성화하거나 권한을 회수하면 방화벽 동작에 영향을 줄 수 있으므로 3.3 담당자와 관리 절차를 맞춘다.

로그 그룹 이름·암호화·전달 권한은 main의 logging 모듈을 재사용한다. ALERT는 log_groups["network_firewall_alert"].name, FLOW는 log_groups["network_firewall_flow"].name을 전달한다. 기본 프로젝트명 cnb에서는 각각 /cnb/nfw-alert, /cnb/nfw-flow다. 로그 설정을 한 모듈에서 관리한다는 의미이며 두 목적지를 하나의 그룹으로 합치는 변경은 하지 않는다.

검사망의 log_groups는 기본값이 없는 필수 입력이다. 전송 리소스는 count 없이 항상 정의하여 주석·null 때문에 로깅이 누락되지 않도록 한다. logging.log_groups 출력에는 전달 정책 의존성을 추가해 그룹과 쓰기 권한이 준비된 후 연결한다. 검사망 모듈 전체에 depends_on을 추가하지 않아 VPC 출력의 상호 참조에 불필요한 순환을 만들지 않는다.

보안 관제의 공통 차단 지표는 event.alert.action="blocked"를 집계하며 시나리오별 지표는 signature_id도 함께 비교한다. NF03처럼 기록만 하는 alert를 차단 횟수로 간주하지 않는다. 실제 로그와 SID 대조는 4.1·관제 담당자와 수행한다.

## 검증과 시연 인계

Terraform fmt·init(-backend=false, -lockfile=readonly)·validate·git diff --check를 실행한다. 원격 CI 결과는 최신 PR 커밋 기준으로 확인한다. 이 문서는 AWS plan·apply·실제 통신이 수행됐다는 증빙이 아니다.

4.6에서 다음 순서로 확인한다.

1. 실제 state 기준 plan에서 의도하지 않은 삭제·교체, 기존 주소의 이동, ALERT·FLOW 전송 설정을 확인한다.
2. 지정 담당자의 apply 직후 두 규칙 그룹이 AWS에서 정상 생성됐는지 확인한다. plan·validate만으로 Suricata 규칙 수락을 확인할 수 없다.
3. 정상 웹·관리 SSH, 공격 SSH, 설치 on/off, 탐지 참조 on/off와 실제 차단 계층을 확인한다.
4. /cnb/nfw-alert·/cnb/nfw-flow 수신과 공통·SID별 차단 지표를 대조한다. 실제 새 로그가 있어야 로그 수집 성공으로 판정한다.
5. 설치·시나리오용 예외를 회수하고 정상 통신을 재확인한다.

단일 AZ(2a) 구성은 고가용성 구성이 아니다. 삭제·정책 연결 변경·서브넷 변경 보호가 켜져 있으므로 실습 종료 시 지정 관리자가 필요한 보호를 먼저 해제한다.
