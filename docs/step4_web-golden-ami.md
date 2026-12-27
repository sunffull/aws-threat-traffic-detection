---
name: web-golden-ami
description: WBS 4.0 웹서버용 골든 AMI를 조회하거나 빌드하고 Terraform에 사용할 AMI ID와 빌드 리소스 정리 여부를 확인하는 절차다.
---

# 4단계. 웹서버 골든 AMI 준비

이 문서는 내부망 웹서버에 사용할 EC2 이미지(골든 AMI)를 준비하는 절차를 안내합니다. 기존 이미지를 재사용할 수 있는지 판단하고, 필요하면 새 이미지를 빌드해 Terraform에 입력할 AMI ID를 확인하는 방법을 다룹니다.

## 대상과 실행 범위

배포 담당자(승민)는 내부망과 분리된 계정 기본 VPC에서 이미지에 필요한 패키지와 DVWA를 미리 설치합니다. 이렇게 하면 내부망 웹서버에 인터넷 연결을 열지 않고도 실습 환경을 구성할 수 있습니다. DB 비밀번호와 합성 데이터는 배포 후 [웹앱 설치](../scripts/web/README.md) 단계에서 설정합니다.

## 사전 조건

승민 PC의 Git Bash에서 저장소 루트로 이동한 뒤 기존 이미지를 확인합니다.

```bash
aws login
export AWS_DEFAULT_REGION=ap-northeast-2
aws ec2 describe-images --owners self --filters Name=tag:Name,Values=cnb-web-golden --query "Images[].[ImageId,State]" --output text
```

사용할 수 있는 기존 이미지가 있고 [빌드 설정](../scripts/web/build_web_ami.sh)이 바뀌지 않았다면 `available` 상태의 AMI ID를 [7단계](step7_demo-tfvars.md)의 `web_server_ami_id`에 사용합니다. 처음 준비하거나 빌드 설정이 변경된 경우에만 새로 빌드합니다.

## 절차

저장소 루트에서 [빌드 스크립트](../scripts/web/build_golden_ami.sh)를 실행하고 마지막에 출력되는 AMI ID를 기록합니다.

```bash
bash scripts/web/build_golden_ami.sh
```

배포용 파일이 이미 있으면 위 명령 대신 `bash scripts/web/build_golden_ami.sh ~/cnb-demo.tfvars`를 실행해 파일의 `web_server_ami_id`를 자동으로 갱신할 수 있습니다. 전체 25~50분이 걸리며 요금은 빌드 1회 100원 안팎, AMI 스냅샷 보관 월 600원 안팎입니다.

스크립트가 하는 일은 아래와 같습니다. 단계마다 시각과 결과를 출력합니다.

| 단계 | 내용 |
|---|---|
| 사전 확인 | `build_web_ami.sh` 줄바꿈이 LF인지, AWS 세션, tfvars를 지정한 경우 `web_server_ami_id` 줄이 있는지, 이전 빌드 SG가 남아 있지 않은지 |
| 조회 | 계정 기본 VPC, 2a 기본 서브넷, Ubuntu 26.04 `20261028` 공식 AMI |
| 빌드 SG | `cnb-web-ami-build`. 인바운드 없음, 아웃바운드 80·443만 |
| 빌드 EC2 | t3.medium, 키 페어·IAM 역할 없음, IMDSv2만, 루트 볼륨은 AWS 관리형 키(`alias/aws/ebs`)로 암호화, user-data는 `build_web_ami.sh` |
| EIP | 계정 가드레일(`cnb-guardrails`)이 시작할 때 공인 IP 자동 할당을 막으므로, 공인 IP 없이 시작한 뒤 EIP를 연결 |
| 대기 | 설치가 끝나면 EC2가 스스로 종료. 최대 40분 기다리고 콘솔 출력에서 `CNB_AMI_BUILD_OK` 확인 |
| EIP 해제 | 빌드 EC2의 인터넷 연결 종료 |
| AMI 생성 | `cnb-web-golden-<날짜>`. available·비공개·암호화를 확인 |
| tfvars 반영 | 경로를 준 경우 `web_server_ami_id = "ami-…"`로 바꿈 |
| 정리 | 성공·실패와 상관없이 EIP 해제, 빌드 EC2 삭제, 빌드 SG 삭제, 남은 리소스 확인 |

## 확인

정상이면 마지막 두 줄이 아래처럼 나옵니다.

```
[hh:mm:ss] 빌드 리소스 정리 확인(남은 EC2·EIP·SG 없음)

GOLDEN_AMI=ami-…
```

AMI는 Terraform 밖에서 만들고 AWS 관리형 키로 암호화하므로 `terraform destroy`를 해도 남고, 다시 apply할 때 그대로 재사용합니다. 3.3 고객 관리형 키는 destroy 때 삭제 대기에 들어가므로 AMI에 쓰지 않습니다. 이전 AMI가 필요 없어지면 아래 정리 절차를 따릅니다.

**실패했을 때** — 스크립트가 `[실패]` 줄과 빌드 EC2 콘솔 출력 마지막 40줄을 보여 주고 빌드 리소스를 정리한 뒤 멈춥니다.

| 메시지 | 조치 |
|---|---|
| 줄바꿈이 CRLF | 안내된 `sed` 명령으로 LF로 바꾼 뒤 다시 실행(커밋하지 않음) |
| AWS 세션이 없음 | `aws login` 후 다시 실행 |
| 이전 빌드 SG가 남아 있음 | `aws ec2 delete-security-group --group-id <ID>` 후 다시 실행 |
| 빌드 스크립트가 끝까지 실행되지 않음 | 콘솔 출력에서 실패한 줄 확인. `snap … hold`, `cloud-init clean --machine-id`처럼 26.04에서 옵션이 다르면 `build_web_ami.sh`에서 해당 줄을 고친 뒤 다시 실행 |
| `[주의] 빌드 리소스가 남아 있습니다` | 표시된 ID를 콘솔이나 CLI로 지움 |

## 정리

스크립트가 EC2, EIP, 보안 그룹을 정리했는지 확인합니다. WBS 5.3에서 보관 중인 AMI와 스냅샷을 삭제하는 방법은 [웹앱 문서의 정리 절](../scripts/web/README.md#정리)을 참고합니다.
