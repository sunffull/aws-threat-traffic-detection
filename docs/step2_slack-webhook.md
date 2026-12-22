---
name: slack-webhook
description: Slack 알림용 웹훅 URL을 SSM Parameter Store에 등록하고 암호화 상태를 확인한 뒤 시연 종료 시 삭제하는 절차다.
---

# 2단계. Slack 웹훅 등록

이 문서는 GuardDuty와 방화벽의 보안 알림을 Slack으로 보내기 위해 웹훅 URL을 AWS Systems Manager(SSM) Parameter Store에 등록하는 절차를 안내합니다. 등록 여부와 암호화 설정을 확인하고 시연 종료 후 파라미터를 삭제하는 방법도 다룹니다.

## 대상과 실행 범위

배포 담당자(승민)가 웹훅 URL을 `SecureString`으로 저장하면 알림 Lambda가 실행될 때 이 값을 읽습니다. Terraform state에 URL이 평문으로 남지 않도록 Terraform에는 파라미터 이름만 전달합니다.

## 사전 조건

팀 AWS 계정에 로그인한 뒤 Bash에서 서울 리전을 지정합니다. [확인](#확인) 명령으로 기존 파라미터를 먼저 조회합니다. 이미 등록되어 있으면 해당 이름을 [7단계 배포용 tfvars](step7_demo-tfvars.md)에 사용합니다.

```bash
export AWS_DEFAULT_REGION=ap-northeast-2
```

## 절차

파라미터가 없을 때 한 번만 실행합니다. 웹훅 URL은 숨김 입력으로 받아 셸 기록에 남기지 않습니다.

```bash
read -rs -p 'Slack 웹훅 URL ' SLACK_WEBHOOK_URL; printf '\n'
aws ssm put-parameter --name /cnb/slack-webhook-url --type SecureString --value "$SLACK_WEBHOOK_URL"
unset SLACK_WEBHOOK_URL
```

## 확인

```bash
aws ssm describe-parameters --parameter-filters Key=Name,Values=/cnb/slack-webhook-url --query "Parameters[].[Name,Type,KeyId]" --output text
```

기본 설정에서 이름은 `/cnb/slack-webhook-url`, 유형은 `SecureString`, 암호화 키는 AWS 관리형 키 `alias/aws/ssm`입니다. 파라미터 이름을 변경했다면 조회·삭제 명령과 `slack_webhook_parameter_name`에도 같은 이름을 사용합니다.

## 정리

WBS 5.3에서 Slack 알림 사용이 끝나면 파라미터를 삭제합니다.

```bash
aws ssm delete-parameter --name /cnb/slack-webhook-url --region ap-northeast-2
```
