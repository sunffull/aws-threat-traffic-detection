---
name: alb-https-certificate
description: WBS 4.2 내부 ALB의 HTTPS 443 리스너가 쓰는 자체 서명 인증서를 만들어 ACM에 가져오고 확인·정리하는 절차입니다. 도메인 소유 검증이 필요한 공인 인증서 발급과 ALB→웹서버 구간의 인증서 준비는 이 문서의 범위에서 제외합니다.
---

# 1단계. ALB HTTPS 인증서 준비

이 문서는 WBS 4.2에서 내부 ALB가 클라이언트의 HTTPS 요청을 처리할 수 있도록 자체 서명 인증서를 생성하고 AWS Certificate Manager(ACM)에 등록하는 절차를 안내합니다. 등록 여부 확인, 만료 전 갱신, 프로젝트 종료 시 삭제 방법도 다룹니다.

## 대상과 실행 범위

Terraform은 ACM에서 인증서를 찾아 내부 ALB의 HTTPS 443 리스너에 연결합니다. `terraform plan`과 `terraform apply`는 인증서를 찾지 못하면 실패하므로, 실행 전에 프로젝트 계정의 서울 리전(`ap-northeast-2`)에서 [등록 상태를 확인합니다](#확인). 유효한 인증서가 있으면 조회 권한이 있는 팀원 모두 같은 인증서를 사용할 수 있습니다.

- **처음 등록할 때** 또는 **다른 AWS 계정에 처음 배포할 때**는 인증서를 만들어 해당 계정의 ACM에 등록합니다.
- **유효기간(60일)이 끝나기 전**에는 새 인증서를 만들어 기존 인증서의 ARN으로 다시 등록합니다.
- **WBS 5.3에서 인증서를 삭제한 후 재배포할 때**는 인증서를 새로 만들어 등록합니다.

프로젝트에 소유권을 검증할 도메인이 없어 자체 서명 인증서를 사용합니다. 개인키가 Terraform state 파일에 저장되는 것을 방지하기 위해 AWS CLI로 ACM에 직접 등록합니다.

## 사전 조건

- 인증서를 등록하는 담당자에게는 `acm:ImportCertificate` 권한이 필요합니다.
- `plan`·`apply`를 실행하는 사용자나 역할에는 인증서 조회 권한(`acm:ListCertificates`, `acm:DescribeCertificate`, `acm:ListTagsForCertificate`)이 필요합니다.
- 인증서를 만드는 PC에는 `-addext` 옵션을 지원하는 OpenSSL 1.1.1 이상이 필요합니다.

## 절차

### 1. 인증서 만들기

저장소 밖의 작업 폴더에서 실행합니다.

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 60 -keyout alb.key -out alb.crt -subj "/CN=*.ap-northeast-2.elb.amazonaws.com" -addext "subjectAltName=DNS:*.ap-northeast-2.elb.amazonaws.com" -addext "basicConstraints=critical,CA:FALSE" -addext "extendedKeyUsage=serverAuth"
```

- ACM은 암호화된 개인키를 받지 않으므로 `-nodes` 옵션으로 암호가 없는 개인키(`alb.key`)를 만듭니다. 이 파일은 저장소에 넣지 않습니다.
- `CA:FALSE`는 이 인증서로 다른 인증서에 서명할 수 없도록 설정합니다.
- Windows Git Bash에서는 `-subj`의 `/`가 경로로 바뀌어 실패할 수 있습니다. PowerShell에서 실행하거나 명령 앞에 `MSYS_NO_PATHCONV=1`을 붙입니다.

### 2. ACM에 가져오기

```bash
aws acm import-certificate --certificate fileb://alb.crt --private-key fileb://alb.key --region ap-northeast-2
```

출력된 `CertificateArn`을 기록합니다. ACM은 개인키를 계정·리전별 KMS 키(`aws/acm`)로 암호화해 보관하고, 인증서를 연결한 ALB만 이 키를 사용합니다.

### 3. 다시 가져오기 (만료 전 갱신·이름 변경)

위의 1절에 따라 새 인증서를 만든 뒤 기존 ARN을 지정해 다시 등록합니다. 인증서의 ARN이 유지되므로 리스너 설정을 변경할 필요가 없습니다.

```bash
aws acm import-certificate --certificate-arn <기존 CertificateArn> --certificate fileb://alb.crt --private-key fileb://alb.key --region ap-northeast-2
```

## 확인

[ALB 설정](../terraform/modules/internal_network/alb.tf)의 `data "aws_acm_certificate" "web_server_alb"`가 조회하는 인증서를 확인합니다.

```bash
aws acm list-certificates --region ap-northeast-2 --query "CertificateSummaryList[?DomainName=='*.ap-northeast-2.elb.amazonaws.com'].[CertificateArn,Type,Status,NotAfter]" --output table
```

유형이 `IMPORTED`이고 상태가 `ISSUED`인 행의 만료일(`NotAfter`)을 확인합니다. 같은 이름의 인증서가 여러 개면 Terraform은 가장 최근 인증서를 사용합니다(`most_recent = true`).

## 정리

### 개인키 삭제

ACM에 인증서가 등록된 것을 확인한 뒤 작업 폴더에서 `alb.key`를 삭제합니다. 인증서를 다시 등록할 때는 키를 새로 만듭니다. `alb.crt`는 공개 정보이므로 보관해도 됩니다.

### 인증서 삭제 (WBS 5.3)

이 인증서는 `terraform destroy`를 실행한 뒤에도 ACM에 남습니다. 리스너에 연결된 동안에는 인증서를 삭제할 수 없으므로 ALB 리스너를 삭제한 뒤 아래 명령을 실행합니다.

```bash
aws acm delete-certificate --certificate-arn <CertificateArn> --region ap-northeast-2
```

## 한계와 확인 범위

- GitHub Actions CI는 `fmt`, `validate`, Checkov 검사를 실행하며 인증서 조회가 필요한 `plan`은 실행하지 않습니다.
- CA 서명이 없는 자체 서명 인증서라 브라우저에 "안전하지 않음" 경고가 표시되고, `curl`을 사용할 때는 `-k` 옵션이 필요합니다.
- ALB와 웹서버 사이의 HTTPS 연결에는 Apache의 기본 자체 서명 인증서(snakeoil)를 사용합니다. ALB는 대상 인증서를 검증하지 않으므로 웹서버용 인증서를 ACM에 따로 등록할 필요가 없습니다. ([ELB 대상 그룹 문서](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html))
