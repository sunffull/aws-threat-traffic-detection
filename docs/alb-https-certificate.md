---
name: alb-https-certificate
description: WBS 4.2 내부 ALB의 HTTPS 443 리스너가 쓰는 자체 서명 인증서를 만들어 ACM에 가져오고 확인·정리하는 절차이며, 도메인 소유 검증이 필요한 공인 인증서 발급이나 ALB→웹서버 구간 인증서 준비에는 쓰지 않는다.
---

# ALB HTTPS 인증서 준비

## 대상과 실행 범위

WBS 4.2에서 내부 ALB의 HTTPS 443 리스너는 ACM에 가져온 자체 서명 인증서를 사용한다. Terraform은 `terraform/modules/internal_network/alb.tf`의 `data "aws_acm_certificate" "web_server_alb"`로 이름이 `*.ap-northeast-2.elb.amazonaws.com`이고 유형이 `IMPORTED`인 최신 인증서를 찾아 리스너에 붙인다.

인증서는 Terraform 밖에서 AWS CLI로 가져온다. Terraform 리소스로 가져오면 개인키가 state 파일에 그대로 남기 때문이다. 공인 인증서는 도메인 소유 검증이 필요한데 프로젝트에 도메인이 없어 사용하지 않는다.

- 프로젝트 계정의 서울 리전(`ap-northeast-2`)에 인증서가 없으면 `terraform plan`과 `apply`가 data source 단계에서 실패한다. 계정·리전마다 한 번 가져오면 같은 계정을 쓰는 사람은 모두 plan할 수 있다.
- GitHub Actions CI는 plan을 실행하지 않으므로(fmt·validate·Checkov) 인증서가 없어도 영향이 없다.
- 다시 가져와야 하는 경우: 인증서 만료(60일), 5.3 정리 후 재배포, 다른 계정에 처음 배포할 때.

## 사전 조건

- 가져오는 사람: `acm:ImportCertificate`
- plan·apply하는 사람: `acm:ListCertificates`, `acm:DescribeCertificate`, `acm:ListTagsForCertificate`(data source 조회)
- OpenSSL 1.1.1 이상(`-addext`)

## 절차

### 1. 인증서 만들기

저장소 밖의 작업 폴더에서 실행한다.

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 60 -keyout alb.key -out alb.crt -subj "/CN=*.ap-northeast-2.elb.amazonaws.com" -addext "subjectAltName=DNS:*.ap-northeast-2.elb.amazonaws.com" -addext "basicConstraints=critical,CA:FALSE" -addext "extendedKeyUsage=serverAuth"
```

- `alb.key`는 암호가 걸리지 않은 개인키다(`-nodes`, ACM은 암호화된 개인키를 받지 않는다). 저장소에 넣지 않는다.
- `CA:FALSE`는 이 인증서로 다른 인증서를 서명하지 못하게 한다.
- Windows Git Bash에서는 `-subj`의 `/`가 경로로 바뀌어 실패할 수 있다. PowerShell에서 실행하거나 명령 앞에 `MSYS_NO_PATHCONV=1`을 붙인다.

### 2. ACM에 가져오기

```bash
aws acm import-certificate --certificate fileb://alb.crt --private-key fileb://alb.key --region ap-northeast-2
```

출력의 `CertificateArn`을 기록한다. ACM은 개인키를 계정·리전별 KMS 키(`aws/acm`)로 암호화해 보관하고, 인증서를 연결한 ALB만 사용한다.

### 3. 다시 가져오기 (만료·이름 변경)

새 인증서를 1단계로 만든 뒤 기존 ARN을 지정해 가져오면 ARN이 그대로 유지되어 리스너를 바꿀 필요가 없다.

```bash
aws acm import-certificate --certificate-arn <기존 CertificateArn> --certificate fileb://alb.crt --private-key fileb://alb.key --region ap-northeast-2
```

## 확인

```bash
aws acm list-certificates --region ap-northeast-2 --query "CertificateSummaryList[?DomainName=='*.ap-northeast-2.elb.amazonaws.com'].[CertificateArn,Type,Status,NotAfter]" --output table
```

유형 `IMPORTED`, 상태 `ISSUED`인 행이 있어야 한다. 같은 이름의 인증서가 여러 개면 data source는 가장 최근 것을 쓴다(`most_recent = true`).

## 정리

### 개인키 삭제

가져오기를 확인한 뒤 작업 폴더의 `alb.key`를 지운다. 다시 가져올 때는 키를 새로 만든다. `alb.crt`는 공개 정보라 보관해도 된다.

### 인증서 삭제 (WBS 5.3)

`terraform destroy`로는 이 인증서가 지워지지 않는다. ALB 리스너가 삭제된 뒤 따로 지운다(리스너에 연결된 동안에는 지울 수 없다).

```bash
aws acm delete-certificate --certificate-arn <CertificateArn> --region ap-northeast-2
```

## 한계와 확인 범위

- CA 서명이 없는 자체 서명 인증서라 브라우저에 "안전하지 않음" 경고가 표시되고, curl은 `-k`가 필요하다.
- ALB→웹서버 구간은 웹서버의 Apache 기본 자체 서명 인증서(snakeoil)를 쓴다. ALB는 대상 인증서를 검증하지 않으므로 별도 준비가 필요 없다([ELB 대상 그룹 문서](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html)).
