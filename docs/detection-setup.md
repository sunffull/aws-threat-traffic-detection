# CNB 탐지 코드 업데이트

## 무엇을 바꾸는가

- 기존 파일에서 빠진 GuardDuty detector 및 외부 접근 Access Analyzer 생성 리소스 추가.
- Config 레코더·전달 채널·역할·S3/KMS 권한을 추가하고, Config 시작 후 CSPM/FSBP/CIS 5.0.0 활성화.
- 기존 GuardDuty severity >= 7 EventBridge → 알림용 Lambda 연결 유지.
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
PR 준비 완료 전에 Config의 적용 범위와 정책 연결을 검토한다. main 병합에는 팀 리뷰 규칙을 따른다.

## 활성화 전 연결해야 하는 값

| 입력 | 연결할 대상 | 담당 지점 |
|---|---|---|
| notification_lambda_arn | 4.3의 같은 계정·서울 리전 알림 Lambda, 별칭 없는 함수 ARN | 알림 담당자 |

모두 배포 전에 Terraform 리소스·다른 모듈 output으로 연결해도 된다. 실제 버킷이 생길 때까지 코드 작성을 기다릴 필요는 없다.
문자열 변수에 리소스를 연결한다면 root main.tf에서 해당 module output을 직접 전달한다. 그래야 생성 의존성이 이어진다.
버킷 이름을 문자열로만 전달할 때는 대상 버킷과 정책이 먼저 준비되어 있어야 한다.
한 리전·계정에 Config 레코더, GuardDuty detector, CSPM 등이 이미 있다면 중복 생성하지 말고 담당자와 소유권/import부터 확인한다.

## 정책 연결: 기존 정책을 통째로 덮어쓰지 말 것

policy-templates/는 기존 bucket/key 정책의 Statement 배열에 병합할 예시다. 완성된 교체 정책이 아니다.
ACCOUNT_ID, CONFIG_LOG_BUCKET은 실제 연결값으로 치환한다.
프로젝트 이름이나 Config prefix를 바꿨다면 예시 ARN/경로도 함께 수정한다.
키 정책의 Resource="*"는 그 키 자체를 뜻한다. 모든 KMS 키에 대한 IAM 권한이 아니다.
Config 역할 예시는 계정 principal과 정확한 aws:PrincipalArn 조건을 함께 사용하므로 역할 생성 전에도 정책을 구성할 수 있다. ACCOUNT_ID 치환 후 담당자가 검토한다.

- Config: 모듈이 역할의 조회·전용 경로 쓰기·KMS 사용 권한을 만든다. 기존 bucket/key 정책이 이를 허용하는지 확인한다. 키 정책이 IAM 위임을 허용하지 않거나 bucket에 명시적 Deny가 있으면 역할 정책만으로 통과하지 못한다.
- Lambda: EventBridge의 호출 권한은 이 모듈이 설정한다. Lambda의 Slack 전송 코드와 네트워크·웹훅 설정은 4.3의 책임이다. GuardDuty 이벤트의 detail을 받아 처리해야 한다. CloudWatch Logs의 base64/gzip 형식과는 다르다.

## 당일 순서: 해찬만 apply, 다른 팀원은 준비·검토

1. aws login으로 인증하고 계정·서울 리전·서비스의 기존 활성화/체험 이력을 확인한다. CLI 설정에 장기 키를 저장하지 않는다.
2. 인프라·버킷·KMS 키·Lambda 및 S3/KMS 정책 연결을 점검한다. Config 로그 버킷을 먼저 준비한다.
3. detection-demo.tfvars.example을 참고해 실제 값과 활성화 범위를 계획에 반영한다. 파일에 비밀 키/Slack 웹훅을 넣지 않는다.
4. enable_guardduty/enable_access_analyzer/enable_securityhub는 사용할 항목만 true로 한다.
5. 지정 apply 담당자가 전체 plan을 검토하고 apply한다. 이 루트는 네트워크까지 포함하므로 이 변수만 바꿔도 전체 코드의 변경 계획을 함께 검토해야 한다. -target으로 임의 분리하지 않는다.
6. Config 레코더 상태, 서비스 상태와 에러를 확인한다. Security Hub Summary/standards 화면을 열어 초기 점수 생성을 기다린다. 초기 점수는 즉시 보장되지 않고 갱신에도 시간이 걸린다.
7. GuardDuty 샘플은 전체 생성 대신 심각도 필터에 맞는 유형 하나만 생성한다. 아래 명령은 배포 후 terraform/에서 담당자가 실행한다.

```bash
aws guardduty create-sample-findings \
  --detector-id "$(/usr/local/bin/terraform output -raw detection_guardduty_detector_id)" \
  --finding-types Backdoor:EC2/DenialOfService.Tcp \
  --region ap-northeast-2
```

8. Finding → EventBridge → Lambda 로그 → Slack을 확인한다. [SAMPLE]/sample=true를 보존하고 화면·보고서에 샘플이라고 쓴다. GuardDuty 실공격 탐지 능력의 검증 결과로 보고하지 않는다. NFW/WAF 로그 기반 4.3 알림 경로와 구분한다.
9. 서비스별로 증빙을 저장한다. CSPM 점수는 AWS 구성 점검 보조자료이며 자체 정책 전체 점수나 규제 준수 인증이 아니다. Access Analyzer는 지원 자원의 리소스 정책을 분석하며 SG를 검사하지 않는다.

## 정리: 담당자가 계획 검토 후 수행

1. enable_securityhub, enable_guardduty, enable_access_analyzer를 false로 돌린 계획을 검토한다. 지정 담당자가 apply해 이 모듈의 자원을 정리한다. delete/cancel 동작에 오류가 있다면 state를 임의로 지우지 말고 실제 서비스 상태부터 확인한다.
2. Config 레코더가 실제 중지/삭제됐는지 확인한다. 이 모듈이 관리하지 않는 기존 recorder/rule은 자동으로 정리되지 않는다. CSPM만 꺼서 완료로 판단하지 않는다.
3. Config 기록의 보관/삭제는 5.3 및 버킷 소유자와 함께 처리한다. 이 모듈은 기존 S3 버킷·객체·KMS 키·Lambda를 삭제하지 않는다.
4. GuardDuty 서비스 연결 역할이 남을 수 있으므로 의존 서비스와 계정 정리 범위를 확인한다. kms 키는 팀 정책에 따라 삭제 예약한다.
5. 다른 네트워크 자원(NFW·TGW·NAT·ALB)도 5.3에서 별도로 정리한다.

## 검증 범위

Terraform 1.16.4의 fmt -check 형식 검사를 통과했고, AWS Provider 6.66.0 다운로드·초기화를 확인했다. 이 생성 환경은 Provider 프로세스의 통신 소켓을 허용하지 않아 validate를 완료하지 못했다. mocked Terraform test나 실제 AWS plan/apply는 실행하지 않았다. 따라서 반드시 사용자 우분투에서 init -backend=false -lockfile=readonly와 validate를 실행해야 한다. 형식 검사만으로 실제 AWS 동작·IAM·S3/KMS 전달·Slack·Finding 생성·과금/체험 상태를 검증한 것은 아니다.
원격 backend를 사용한 실제 plan과 CI/Checkov 검토, 시연일 통합 시험이 남아 있다.

## 근거

- https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector
- https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/accessanalyzer_analyzer
- https://docs.aws.amazon.com/securityhub/latest/userguide/securityhub-setup-prereqs.html
- https://docs.aws.amazon.com/config/latest/developerguide/iamrole-permissions.html
- https://docs.aws.amazon.com/guardduty/latest/ug/sample_findings.html

팀 규칙: infra/ 브랜치, Terraform 1.16.4, AWS Provider 기존 lock 사용, 기능별 모듈, 세부 작업별 커밋, Draft PR에서 CI 확인, 실제 실패 ID로만 Checkov 예외 판단. 이 패키지는 예외 주석을 미리 넣지 않는다.
