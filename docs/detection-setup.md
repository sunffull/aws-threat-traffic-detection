# CNB 탐지 코드 업데이트

## 무엇을 바꾸는가

- 기존 파일에서 빠진 GuardDuty detector 및 외부 접근 Access Analyzer 생성 리소스 추가.
- Config 레코더·전달 채널·역할·S3/KMS 권한을 추가하고, Config 시작 후 CSPM/FSBP/CIS 5.0.0 활성화.
- 기존 GuardDuty severity >= 7 EventBridge → 알림용 Lambda 연결 유지.
- Macie 활성화와 합성 파일 1회 검사를 분리. 검사 버킷·경로와 KMS로 암호화할 결과 저장소 지정.
- 모든 활성화 변수 기본값 false. Inspector는 검토 후 제외: 의도적으로 취약한 앱을 시연하는 이번 범위에서 통제·탐지 검증을 우선.
- 파일은 기능별 모듈에 두고 main.tf로 연결. 변수는 모듈 variables.tf, 출력은 outputs.tf에 분리.
- 엔진은 AWS가 제공하고 탐지 범위·통제 설정·연결·운영은 프로젝트에서 담당.

버킷이나 KMS 키, Lambda를 임의로 만들지 않는다. 네트워크·컴퓨트 코드는 변경하지 않는다.
현재 코드는 아직 배포하지 않았다는 전제로 리소스의 main 이름을 역할 중심으로 정리했다.
이미 이 모듈을 apply한 이력이 있다면 이 업데이트를 바로 적용하지 말고 moved/import와 기존 state를 먼저 검토한다.

## 지금 할 일: 로컬 코드 반영 및 검사

ZIP을 압축 해제한 폴더에서 다음 명령을 실행한다.

```bash
python3 install.py --write ~/aws-threat-traffic-detection
cd ~/aws-threat-traffic-detection/terraform
/usr/local/bin/terraform fmt main.tf detection_inputs.tf detection_outputs.tf
/usr/local/bin/terraform fmt -recursive modules/detection
/usr/local/bin/terraform init -backend=false -lockfile=readonly
/usr/local/bin/terraform validate
```

명령 하나가 오류를 내면 다음 명령으로 넘어가지 않는다.
설치 스크립트는 infra/ 브랜치와 기존 루트 변수를 확인하고 변경 파일을 ~/cnb-detection-backups/에 먼저 백업한다.
설치기는 Git 커밋·push·인증·Terraform 실행·AWS 배포를 수행하지 않는다.
variables.tf의 기존 공통 변수·enable 변수는 유지한다. 루트 main.tf에서는 detection 모듈 블록만 교체한다.
추가 입력은 detection_inputs.tf에 두므로 기존 variables.tf와 중복 추가하지 않는다.
기존 main.tf의 네트워크 모듈은 보존된다. 같은 설치기를 다시 실행해도 입력 변수를 중복 추가하지 않는다.
검사 성공 후 git diff로 변경을 확인하고 기능별 커밋을 같은 infra 브랜치에 push한다.
Draft PR을 열어 팀 Terraform CI/Checkov 결과를 확인한다. 실제 실패 ID 없이 예외 주석을 미리 넣지 않는다.
PR 준비 완료 전에 Config·Macie의 적용 범위와 정책 연결을 검토한다. main 병합에는 팀 리뷰 규칙을 따른다.

## 활성화 전 연결해야 하는 값

| 입력 | 연결할 대상 | 담당 지점 |
|---|---|---|
| notification_lambda_arn | 4.3의 같은 계정·서울 리전 알림 Lambda, 별칭 없는 함수 ARN | 알림 담당자 |
| config_log_bucket_name | Config 기록을 저장할 기존 S3 버킷 | 3.2 logging 담당자 |
| config_log_prefix | 기본 config. CloudTrail 저장 경로와 분리 | logging 담당자 |
| config_log_kms_key_arn | 위 버킷 기록을 암호화할 고객 관리형 키 | 3.3 암호화 담당자 |
| macie_source_bucket_name | 같은 계정·서울 리전 합성 고객 데이터 버킷 | 4.0 데이터 담당자 |
| macie_source_prefix | 기본 synthetic/. 이 경로에 업로드한 지원 형식만 검사 | 데이터 담당자 |
| macie_results_bucket_name | 검사 결과 저장용 기존 S3 버킷 | logging/데이터 담당자 |
| macie_results_kms_key_arn | 결과 저장소와 같은 리전의 고객 관리형 대칭 암호화 키 | 암호화 담당자 |

모두 배포 전에 Terraform 리소스·다른 모듈 output으로 연결해도 된다. 실제 버킷이 생길 때까지 코드 작성을 기다릴 필요는 없다.
문자열 변수에 리소스를 연결한다면 root main.tf에서 해당 module output을 직접 전달한다. 그래야 생성 의존성이 이어진다.
버킷 이름을 문자열로만 전달할 때는 대상 버킷과 정책이 먼저 준비되어 있어야 한다.
한 리전·계정에 Config 레코더, GuardDuty detector, CSPM 등이 이미 있다면 중복 생성하지 말고 담당자와 소유권/import부터 확인한다.

## 정책 연결: 기존 정책을 통째로 덮어쓰지 말 것

policy-templates/는 기존 bucket/key 정책의 Statement 배열에 병합할 예시다. 완성된 교체 정책이 아니다.
ACCOUNT_ID, CONFIG_LOG_BUCKET, MACIE_RESULTS_BUCKET은 실제 연결값으로 치환한다.
프로젝트 이름이나 Config prefix를 바꿨다면 예시 ARN/경로도 함께 수정한다.
키 정책의 Resource="*"는 그 키 자체를 뜻한다. 모든 KMS 키에 대한 IAM 권한이 아니다.
Config 역할·Macie 서비스 역할 예시는 계정 principal과 정확한 aws:PrincipalArn 조건을 함께 사용하므로 역할 생성 전에도 정책을 구성할 수 있다. ACCOUNT_ID 치환 후 담당자가 검토한다.

- Config: 모듈이 역할의 조회·전용 경로 쓰기·KMS 사용 권한을 만든다. 기존 bucket/key 정책이 이를 허용하는지 확인한다. 키 정책이 IAM 위임을 허용하지 않거나 bucket에 명시적 Deny가 있으면 역할 정책만으로 통과하지 못한다.
- Macie 결과: Macie 서비스가 결과 prefix에 쓸 bucket 정책과 kms:GenerateDataKey/kms:Encrypt 키 정책이 필요하다. 관련 예시 2개를 담당자가 병합한다.
- Macie 입력: AWSServiceRoleForAmazonMacie가 대상 객체를 읽을 수 있어야 한다. SSE-KMS이면 입력 키에 kms:Decrypt 권한도 필요하다. S3의 명시적 Deny, endpoint-only 정책이 Macie 서비스 역할을 차단하지 않는지 확인한다. 퍼블릭 접근을 열어서 해결하지 않는다.
- Lambda: EventBridge의 호출 권한은 이 모듈이 설정한다. Lambda의 Slack 전송 코드와 네트워크·웹훅 설정은 4.3의 책임이다. GuardDuty 이벤트의 detail을 받아 처리해야 한다. CloudWatch Logs의 base64/gzip 형식과는 다르다.

## Macie 방식과 무료 체험 범위

이 업데이트의 선택지는 특정 synthetic/ 경로를 대상으로 하는 ONE_TIME 작업이다.
이 지정 작업은 자동 탐지 30일·150GB 체험과 별도 과금 기준이다. 월 1GB 무료 구간은 계정 전체 사용량 기준이므로 다른 검사량을 확인한다.
샘플 CSV는 수백 바이트 수준이며 실제 고객 정보가 없다. 자동 탐지는 서비스 기본 설정으로 별도로 시작될 수 있다.
이번에 지정 작업만 시연하려면 Macie 활성화 직후, 지정 작업 생성 전 자동 탐지 상태를 확인한다.
자동 탐지를 제외하기로 정했다면 다음 명령은 시연일에 담당자가 실행한다. 이 패키지는 해당 명령을 자동 실행하지 않는다.

```bash
aws macie2 get-automated-discovery-configuration --region ap-northeast-2
aws macie2 update-automated-discovery-configuration --status DISABLED --region ap-northeast-2
```

Macie 자동 탐지를 쓰기로 결정했다면 이 작업 방식·비용 설명을 먼저 바꾼다. 자동 탐지는 표본 검사라 당일 특정 파일 탐지를 보장하지 않는다.

샘플 CSV의 CNB-DEMO-000001 같은 문자열은 별도의 사용자 정의 탐지기로 찾는다.
이 결과는 “합성 표식 패턴을 탐지했다”는 증거다. 실제 개인정보 탐지나 S등급 판정 증거가 아니다.
AWS 관리형 식별자의 탐지 여부는 데이터 유형·언어·키워드·검증 규칙에 따라 달라진다.
4.0의 합성 고객 CSV를 주 대상으로 사용하고 관리형 유형 탐지 결과를 실제 화면에서 확인한다.
관리형 탐지가 없고 사용자 정의 표식만 탐지됐다면 그 차이를 보고서에 그대로 기록한다.

## 당일 순서: 해찬만 apply, 다른 팀원은 준비·검토

1. aws login으로 인증하고 계정·서울 리전·서비스의 기존 활성화/체험 이력을 확인한다. CLI 설정에 장기 키를 저장하지 않는다.
2. 인프라·버킷·KMS 키·Lambda 및 S3/KMS 정책 연결을 점검한다. Config 로그/결과 버킷을 먼저 준비한다.
3. detection-demo.tfvars.example을 참고해 실제 값과 활성화 범위를 계획에 반영한다. 파일에 비밀 키/Slack 웹훅을 넣지 않는다.
4. enable_guardduty/enable_access_analyzer/enable_securityhub는 사용할 항목만 true로 한다. Macie를 선택한다면 enable_macie=true, enable_macie_job=false로 서비스부터 활성화한다. enable_macie_job은 아직 false다.
5. 지정 apply 담당자가 전체 plan을 검토하고 apply한다. 이 루트는 네트워크까지 포함하므로 이 변수만 바꿔도 전체 코드의 변경 계획을 함께 검토해야 한다. -target으로 임의 분리하지 않는다.
6. Config 레코더 상태, 서비스 상태와 에러를 확인한다. Security Hub Summary/standards 화면을 열어 초기 점수 생성을 기다린다. 초기 점수는 즉시 보장되지 않고 갱신에도 시간이 걸린다.
7. Macie를 선택했다면 위 자동 탐지 상태를 확인하고, 합의한 방식으로 설정한다. samples/customers.csv 또는 4.0 합성 파일을 지정 입력 버킷의 synthetic/ 경로에 업로드한다. 파일이 존재하는 것을 확인한 뒤 enable_macie_job=true로 plan/apply해 1회 검사를 생성한다. 이것은 실제 검사를 실행하는 단계다.
8. Macie 작업 완료 여부와 통계, 오류, 결과 및 Finding 유형을 확인한다. 샘플 표식과 관리형 식별자를 구분해 캡처한다. 파일이 나중에 올라온 경우 완료된 ONE_TIME 작업은 자동 재실행되지 않는다. 재실행은 담당자와 새 작업 생성 계획을 검토한다.
9. GuardDuty 샘플은 전체 생성 대신 심각도 필터에 맞는 유형 하나만 생성한다. 아래 명령은 배포 후 terraform/에서 담당자가 실행한다.

```bash
aws guardduty create-sample-findings \
  --detector-id "$(/usr/local/bin/terraform output -raw detection_guardduty_detector_id)" \
  --finding-types Backdoor:EC2/DenialOfService.Tcp \
  --region ap-northeast-2
```

10. Finding → EventBridge → Lambda 로그 → Slack을 확인한다. [SAMPLE]/sample=true를 보존하고 화면·보고서에 샘플이라고 쓴다. GuardDuty 실공격 탐지 능력의 검증 결과로 보고하지 않는다. NFW/WAF 로그 기반 4.3 알림 경로와 구분한다.
11. 서비스별로 증빙을 저장한다. CSPM 점수는 AWS 구성 점검 보조자료이며 자체 정책 전체 점수나 규제 준수 인증이 아니다. Access Analyzer는 지원 자원의 리소스 정책을 분석하며 SG를 검사하지 않는다.

## 정리: 담당자가 계획 검토 후 수행

1. Macie 검사 상태·증빙부터 확인한다. 검사 중이면 완료를 기다리거나 담당자가 중단한다.
2. enable_macie_job, enable_macie, enable_securityhub, enable_guardduty, enable_access_analyzer를 false로 돌린 계획을 검토한다. 지정 담당자가 apply해 이 모듈의 자원을 정리한다. delete/cancel 동작에 오류가 있다면 state를 임의로 지우지 말고 실제 서비스 상태부터 확인한다.
3. Config 레코더가 실제 중지/삭제됐는지 확인한다. 이 모듈이 관리하지 않는 기존 recorder/rule은 자동으로 정리되지 않는다. CSPM만 꺼서 완료로 판단하지 않는다.
4. 시연용 합성 파일·Config 기록·Macie 결과의 보관/삭제는 5.3 및 버킷 소유자와 함께 처리한다. 이 모듈은 기존 S3 버킷·객체·KMS 키·Lambda를 삭제하지 않는다.
5. Macie/GD 서비스 연결 역할이 남을 수 있으므로 의존 서비스와 계정 정리 범위를 확인한다. kms 키는 팀 정책에 따라 삭제 예약한다.
6. 다른 네트워크 자원(NFW·TGW·NAT·ALB)도 5.3에서 별도로 정리한다.

## 검증 범위

Terraform 1.16.4의 fmt -check 형식 검사를 통과했고, AWS Provider 6.66.0 다운로드·초기화를 확인했다. 이 생성 환경은 Provider 프로세스의 통신 소켓을 허용하지 않아 validate를 완료하지 못했다. mocked Terraform test나 실제 AWS plan/apply는 실행하지 않았다. 따라서 반드시 사용자 우분투에서 init -backend=false -lockfile=readonly와 validate를 실행해야 한다. 형식 검사만으로 실제 AWS 동작·IAM·S3/KMS 전달·Slack·Finding 생성·과금/체험 상태를 검증한 것은 아니다.
원격 backend를 사용한 실제 plan과 CI/Checkov 검토, 시연일 통합 시험이 남아 있다.

## 근거

- https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector
- https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/accessanalyzer_analyzer
- https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub-setup-prereqs.html
- https://docs.aws.amazon.com/config/latest/developerguide/iamrole-permissions.html
- https://docs.aws.amazon.com/macie/latest/user/discovery-results-repository-s3.html
- https://aws.amazon.com/macie/pricing/
- https://docs.aws.amazon.com/guardduty/latest/ug/sample_findings.html

팀 규칙: infra/ 브랜치, Terraform 1.16.4, AWS Provider 기존 lock 사용, 기능별 모듈, 세부 작업별 커밋, Draft PR에서 CI 확인, 실제 실패 ID로만 Checkov 예외 판단. 이 패키지는 예외 주석을 미리 넣지 않는다.
