---
name: s3-approved-object
description: 시나리오 5에서 웹서버가 읽을 수 있는 S3 공지 파일을 준비하고 배포에 필요한 객체 ARN을 확인하는 절차다.
---

# 3단계. 시나리오 5 승인 S3 객체 준비

이 문서는 시나리오 5에서 웹서버가 승인된 파일만 읽을 수 있는지 확인하기 위해 S3 버킷을 만들고 공지 파일(승인 객체 A)을 업로드하는 절차를 안내합니다. Terraform에 입력할 객체 식별자(ARN) 확인, 시연용 서명 URL 발급, 시연 종료 후 정리 방법도 다룹니다.

## 대상과 실행 범위

내부망 S3 엔드포인트 정책은 `s3_read_object_arns`에 지정한 객체의 `GetObject`만 허용합니다. 목록이 비어 있으면 모든 객체에 대한 읽기를 거부합니다. 비교용 객체 B는 만들지 않습니다.

## 사전 조건

팀 AWS 계정에 로그인하고 Bash와 OpenSSL을 준비합니다. 임시 파일 `notice-a.txt`를 만들고 지울 수 있는 빈 작업 폴더에서 실행합니다. 객체에는 O등급(공지) 합성 문구만 넣고, S등급 합성 데이터는 웹서버 MariaDB에만 둡니다.

## 절차

배포 전에 한 번 실행합니다. 버킷 이름이 중복되지 않도록 무작위 접미사를 붙입니다. 확인 단계까지 같은 터미널을 사용합니다.

```bash
export AWS_DEFAULT_REGION=ap-northeast-2
S3_BUCKET="cnb-scenario5-approved-$(openssl rand -hex 3)"
aws s3api create-bucket --bucket "$S3_BUCKET" --create-bucket-configuration LocationConstraint=ap-northeast-2
aws s3api put-public-access-block --bucket "$S3_BUCKET" --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$S3_BUCKET" --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
printf 'CNB 공지(O등급 합성 데이터). 시나리오5 승인 객체 A. 개인정보 없음.\n' > notice-a.txt
aws s3api put-object --bucket "$S3_BUCKET" --key approved/notice-a.txt --body notice-a.txt --server-side-encryption AES256
rm notice-a.txt
```

## 확인

```bash
aws s3api head-object --bucket "$S3_BUCKET" --key approved/notice-a.txt --query ServerSideEncryption --output text
printf 'arn:aws:s3:::%s/approved/notice-a.txt\n' "$S3_BUCKET"
```

첫 줄에 `AES256`이 표시되는지 확인하고, 다음 줄의 객체 ARN을 [7단계 배포용 tfvars](step7_demo-tfvars.md)의 `s3_read_object_arns`에 넣습니다. 버킷 이름을 다시 확인하려면 아래 명령을 사용합니다.

```bash
aws s3api list-buckets --query "Buckets[?starts_with(Name,'cnb-scenario5-approved-')].Name" --output text
```

시연 순서 18 직전에 해당 객체의 서명 URL을 발급합니다. 유효기간은 5분입니다. 아래 명령과 정리 명령의 `<버킷>`을 위에서 생성한 버킷 이름으로 바꿉니다.

```bash
aws s3 presign "s3://<버킷>/approved/notice-a.txt" --expires-in 300 --region ap-northeast-2
```

## 정리

WBS 5.3에서 시연용 객체를 삭제한 뒤 빈 버킷을 삭제합니다.

```bash
aws s3 rm "s3://<버킷>/approved/notice-a.txt" --region ap-northeast-2
aws s3api delete-bucket --bucket "<버킷>" --region ap-northeast-2
```
