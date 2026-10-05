# Checkov 예외 처리 규칙

> - 담당: WBS 2.1 세진
> - 대상: Terraform 코드 작성자 전원 (WBS 3.0~3.7, 4.3 등 Terraform 코드를 작성하는 모든 업무)
> - 기준: `bridgecrewio/checkov-action` v12.3126.0, Checkov 3.3.20
> - 예외 기록 목록: [checkov-skip-list.md](./checkov-skip-list.md)

## 요약

1. 걸리면 먼저 코드를 고친다.
2. 꼭 필요할 때만 리소스 안쪽에 `#checkov:skip=ID: 사유` 주석을 달고, [checkov-skip-list.md](./checkov-skip-list.md)에 기록한다.

## 1. 목적

`terraform/` 디렉터리의 Terraform 코드는 GitHub Actions의 `Terraform CI` workflow에서 Checkov 검사를 받는다.
workflow는 `soft_fail: false`로 설정되어 있어 Checkov 정책 위반이 발견되면 CI가 실패한다.

이 문서는 다음 사항을 통일하기 위해 작성한다.

- Checkov 정책 위반 발생 시 처리 방법
- 아키텍처상 필요한 설정에 대한 예외 처리 방법
- 예외 사항의 기록 및 추적 방법

## 2. 기본 원칙

1. **Checkov 정책 위반이 발생하면 먼저 코드를 수정하여 통과시키는 것을 원칙으로 한다.**
2. 아키텍처상 반드시 필요한 설정이 일반적인 Checkov 보안 정책과 충돌하는 경우에만 예외 처리를 허용한다.
3. 예외는 **Terraform 코드의 주석으로만 관리한다.**
   다음 방식으로 Checkov 검사를 우회하지 않는다.
   - workflow(checkov-action)의 `skip_check` 입력값
   - CLI의 `--skip-check` 옵션
   - `.checkov.yaml` 등 별도 설정 파일을 이용한 전역 예외
   - 파일 또는 디렉터리 전체 제외
4. Check ID는 기억이나 추측으로 작성하지 않고 **GitHub Actions의 실제 Checkov 실패 로그에서 확인한 값을 사용한다.**
5. 예외는 **특정 리소스 + 특정 Check ID 조합**에 대해서만 적용한다.
6. 하나의 리소스에서 여러 정책을 예외 처리해야 하는 경우 각각 별도의 `checkov:skip` 주석을 작성한다.
7. **모든 예외는** skip 주석을 추가하는 PR에서 [`checkov-skip-list.md`](./checkov-skip-list.md)에 기록한다. (WBS 3.1과 5.2에서 쓰임.)

## 3. 예외 주석 작성 형식

예외 주석은 대상 리소스 블록 내부 상단에 작성한다. `#`과 `checkov:skip` 사이에는 공백을 넣지 않는다. 콜론(`:`) 뒤의 공백은 허용한다.

```hcl
resource "aws_security_group" "vpn" {
  #checkov:skip=<CHECK_ID>: <사유>

  # 리소스 설정
}
```

### 작성 규칙

| 항목     | 규칙                                                         |
| -------- | ------------------------------------------------------------ |
| 형식     | `#checkov:skip=<Check ID>: <사유>` (`#` 뒤 공백 없음)        |
| Check ID | GitHub Actions의 Checkov 실패 로그에서 복사                  |
| 사유     | 해당 설정이 아키텍처상 필요한 이유를 구체적으로 한 줄로 작성 |

예:

```hcl
resource "aws_example" "example" {
  #checkov:skip=CKV_AWS_150: 시연 종료 후 일괄 자원 정리를 위해 삭제 보호 미사용, 삭제 권한은 인프라 담당자로 제한
  ...
}
```

## 4. Checkov 실패 처리 흐름

```text
GitHub Actions 실패
        ↓
Checkov 로그에서 Check ID / Resource / File 확인
        ↓
실제 보안 취약점 또는 잘못된 설정인가?
        ├─ 예
        │   ↓
        │ 코드 수정
        │   ↓
        │ 재push
        │   ↓
        │ Checkov 재검증
        │
        └─ 아니오
            ↓
        아키텍처상 반드시 필요한 설정인가?
            ├─ 아니오 → 코드 및 설계 재검토
            │
            └─ 예
                ↓
        해당 리소스에 checkov:skip 주석 작성
                ↓
        checkov-skip-list.md에 기록 (같은 PR)
                ↓
        재push 및 CI 통과 확인
                ↓
        일반 PR 리뷰 승인 후 병합
```
