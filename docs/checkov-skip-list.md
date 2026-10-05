# Checkov 예외 목록

> 예외 처리 규칙은 [checkov-exceptions.md](./checkov-exceptions.md)를 참고한다.

`checkov:skip` 주석을 추가한 **모든 예외**를 이 표에 기록한다. 규제 직결 여부는 `규제 직결` 열로 구분한다.

Terraform 코드의 주석이 예외의 원본이고, 이 표는 예외 추적, WBS 3.1 예외 목록, WBS 5.2 규제 매핑을 위한 보조 자료로 사용한다.

## 기록 방법

- 예외 주석을 추가하는 **같은 PR**에서 이 표에 행을 추가한다.
- Check ID는 GitHub Actions의 Checkov 실패 로그에서 확인한 값을 쓴다.
- `규제 직결` 열은 Phase 5 규제 대응표를 기준으로 `Y` 또는 `N`으로 적는다.
- `Y`인 행은 `규제 조항`을 반드시 적는다. 대응표에서 찾을 수 없으면 임의로 쓰지 않고 `확인 필요`로 적는다. `N`인 행은 `-`로 적는다.
- `확인 필요` 행은 PR 병합을 막지 않는다. PR 설명에서 WBS 5.2 담당자(승민)를 언급하고, 5.2 담당자가 Phase 5 시작(11/21) 전까지 조항을 확정하여 코드 주석과 이 표를 함께 수정한다.
- skip 주석을 제거하면 해당 행도 같은 PR에서 삭제한다. 표의 행은 현재 코드의 skip과 일치해야 한다.

아래 `(예시)` 행은 양식 설명용이며, 실제 기록이 생기면 삭제한다.

## 예외 목록

| Check ID             | 리소스                             | 파일                                     | 사유                                               | 규제 직결 | 규제 조항 | 작성자 | PR  |
| -------------------- | ---------------------------------- | ---------------------------------------- | -------------------------------------------------- | --------- | --------- | ------ | --- |
| (예시) `CKV_AWS_XXX` | `aws_cloudwatch_log_group.example` | `terraform/modules/logging/<파일>.tf`    | 시연 종료 후 삭제 예정, 장기 보존은 설계로 관리    | Y         | 제18조    | (예시) | #00 |
| (예시) `CKV_AWS_YYY` | `aws_kms_key.example`              | `terraform/modules/encryption/<파일>.tf` | 시연 종료 후 삭제 예약 처리, 키 순환은 설계로 서술 | Y         | 확인 필요 | (예시) | #00 |
| (예시) `CKV_AWS_ZZZ` | `aws_lambda_function.example`      | `terraform/modules/alerting/<파일>.tf`   | Slack Webhook 호출을 위해 VPC 밖에 배치            | N         | -         | (예시) | #00 |

## 현황 확인

코드에 남아 있는 Checkov skip 전체는 다음 명령으로 확인한다. 이 표와 대조하여 누락이 없는지 점검한다.

```bash
grep -rn "checkov:skip" terraform --include="*.tf"
```
