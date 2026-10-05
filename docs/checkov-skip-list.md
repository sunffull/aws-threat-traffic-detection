# Checkov 예외 목록

> 예외 처리 규칙은 [checkov-exceptions.md](./checkov-exceptions.md)를 참고한다.

`checkov:skip` 주석을 추가한 **모든 예외**를 이 표에 기록한다.

Terraform 코드의 주석이 예외의 원본이고, 이 표는 예외 추적, WBS 3.1 예외 목록, WBS 5.2 규제 매핑을 위한 보조 자료로 사용한다.

## 기록 방법

- 예외 주석을 추가하는 **같은 PR**에서 이 표에 행을 추가한다.
- Check ID는 GitHub Actions의 Checkov 실패 로그에서 확인한 값을 쓴다.
- skip 주석을 제거하면 해당 행도 같은 PR에서 삭제한다. 표의 행은 현재 코드의 skip과 일치해야 한다.

아래 `(예시)` 행은 양식 설명용이며, 실제 기록이 생기면 삭제한다.

## 예외 목록

| Check ID             | 리소스                             | 파일                                     | 사유                                               | 작성자 | PR  |
| -------------------- | ---------------------------------- | ---------------------------------------- | -------------------------------------------------- | ------ | --- |
| (예시) `CKV_AWS_XXX` | `aws_cloudwatch_log_group.example` | `terraform/modules/logging/<파일>.tf`    | 시연 종료 후 삭제 예정, 장기 보존은 설계로 관리    | (예시) | #00 |

## 현황 확인

코드에 남아 있는 Checkov skip 전체는 다음 명령으로 확인한다. 이 표와 대조하여 누락이 없는지 점검한다.

```bash
grep -rn "checkov:skip" terraform --include="*.tf"
```
