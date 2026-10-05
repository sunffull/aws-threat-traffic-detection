# Checkov 예외 처리 규칙

> - 담당: WBS 2.1 세진
> - 대상: Terraform 코드 작성자 전원 (WBS 3.0~3.7, 4.3 등 Terraform 코드를 작성하는 모든 업무)
> - 기준: `bridgecrewio/checkov-action` v12.3126.0, Checkov 3.3.20
> - 예외 기록 목록: [checkov-skip-list.md](./checkov-skip-list.md)

## 요약

---

1. 걸리면 먼저 코드를 고친다.
2. 꼭 필요할 때만 리소스 안쪽에 `#checkov:skip=ID: 사유` 주석을 달고, [checkov-skip-list.md](./checkov-skip-list.md)에 기록한다.
3. Flow Logs, CloudTrail, 암호화 등 규제 직결 항목은 skip을 지양한다. 불가피하면 조항 번호를 병기하고 목록의 `규제 직결` 열을 Y로 적는다. 조항이 불명확하면 `확인 필요`로 적고 PR 설명에서 WBS 5.2 담당자(승민)를 언급한다.

## 1. 목적

---

`terraform/` 디렉터리의 Terraform 코드는 GitHub Actions의 `Terraform CI` workflow에서 Checkov 검사를 받는다.
workflow는 `soft_fail: false`로 설정되어 있어 Checkov 정책 위반이 발견되면 CI가 실패한다.

이 문서는 다음 사항을 통일하기 위해 작성한다.

- Checkov 정책 위반 발생 시 처리 방법
- 아키텍처상 필요한 설정에 대한 예외 처리 방법
- 규제와 직접 연결되는 Checkov 항목의 관리 방법
- 예외 사항의 기록 및 추적 방법

## 2. 기본 원칙

---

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
7. **모든 예외는** skip 주석을 추가하는 PR에서 [`checkov-skip-list.md`](./checkov-skip-list.md)에 기록한다. WBS 3.1과 5.2가 예외 처리한 항목의 목록과 사유를 요구하기 때문이다. 규제 직결 여부는 목록의 `규제 직결` 열로 구분한다.

## 3. 예외 주석 작성 형식

---

예외 주석은 대상 리소스 블록 내부 상단에 작성한다. `#`과 `checkov:skip` 사이에는 공백을 넣지 않는다. 콜론(`:`) 뒤의 공백은 허용한다.

```hcl
resource "aws_security_group" "vpn" {
  #checkov:skip=<CHECK_ID>: <사유> / <규제 조항>

  # 리소스 설정
}
```

### 작성 규칙

| 항목      | 규칙                                                                |
| --------- | ------------------------------------------------------------------- |
| 형식      | `#checkov:skip=<Check ID>: <사유> / <규제 조항>` (`#` 뒤 공백 없음) |
| Check ID  | GitHub Actions의 Checkov 실패 로그에서 복사                         |
| 사유      | 해당 설정이 아키텍처상 필요한 이유를 구체적으로 한 줄로 작성        |
| 규제 조항 | 규제와 직접 연결된 항목이면 반드시 기재. 무관하면 생략              |

예:

```hcl
resource "aws_example" "example" {
  #checkov:skip=CKV_AWS_150: 시연 종료 후 일괄 자원 정리를 위해 삭제 보호 미사용, 삭제 권한은 인프라 담당자로 제한
  ...
}
```

```hcl
resource "aws_example" "example" {
  #checkov:skip=CKV_AWS_YYY: 시연 환경의 제약으로 인한 예외 / 금보원 5.5

  ...
}
```

## 4. 규제 직결 항목

---

Flow Logs, CloudTrail, 암호화처럼 규제 및 보안 통제와 직접 연결되는 항목은 원칙적으로 예외 처리하지 않는다.
이러한 설정은 WBS 5.2 규제 매핑의 구현 근거가 될 수 있으므로, 단순히 CI 통과를 위해 skip해서는 안 된다.

불가피하게 예외 처리가 필요한 경우 **코드 작성자**는 다음을 모두 수행한다.

1. 코드 주석에 예외 사유 작성
2. 관련 규제 조항 번호 병기
3. [`checkov-skip-list.md`](./checkov-skip-list.md)에 추가 (`규제 직결` 열 = Y)
4. PR 설명에 예외 사유 명시
5. `확인 필요` 행이 있으면 PR 설명에서 WBS 5.2 담당자(승민)를 언급 (병합은 일반 리뷰 승인으로 진행)

### 규제 조항 확인

**Check ID는 기술적인 검사 번호이며 규제 조항 번호가 아니다.** ID의 유무로 규제 직결 여부를 판단하지 않는다.

1. **검사 의미 확인:** 실패 로그의 정책 설명을 읽고, 불명확하면 [Checkov Policy Index](https://www.checkov.io/5.Policy%20Index/terraform.html)에서 확인한다.
2. [프로젝트 계획 문서](https://claude.ai/artifact/Dn9XJoDdU8dCAWehhLvCzT)의 **Phase 5 초반 규제 대응표**를 먼저 확인한다.
3. **대응표에서 찾을 수 없는 경우:** 임의로 조항을 쓰지 않고 `확인 필요`로 적는다. `확인 필요`는 PR 병합을 막지 않는다. 원문(전자금융감독규정, 금융보안원 「상용 클라우드컴퓨팅서비스 이용 참고서」(AWS, 2025)) 대조와 조항 확정은 5.2 담당자(승민)가 Phase 5 시작(11/21) 전까지 별도로 하며, 확정되면 코드 주석과 skip-list를 함께 수정한다.
4. **리뷰:** 일반 리뷰어는 PR 리뷰에서 병기된 조항이 대응표와 맞는지 확인한다.

## 5. 주석 용도 구분

---

Terraform 코드에는 Checkov 예외 처리와 규제 근거 기록을 위한 주석이 함께 사용될 수 있으므로 용도를 구분한다.

| 주석                | 용도                                      |
| ------------------- | ----------------------------------------- |
| `#checkov:skip=...` | 특정 리소스의 특정 Checkov 정책 예외 처리 |
| `# 제15조①3: ...`   | 규제 근거 기록. Checkov 예외 처리와 무관  |

예:

```hcl
resource "aws_example" "example" {
  # 제18조: 접속기록 보관 및 관리
  #checkov:skip=CKV_AWS_XXX:시연 환경의 제약으로 인한 예외 / 제18조

  ...
}
```

## 6. Checkov 실패 처리 흐름

---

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
        아키텍처상 의도된 설정인가?
            ├─ 아니오 → 코드 및 설계 재검토
            │
            └─ 예
                ↓
        해당 리소스에 checkov:skip 주석 작성
                ↓
        checkov-skip-list.md에 기록 (같은 PR)
                ↓
        규제 직결 항목인가?
            ├─ 아니오 → 재push 및 CI 확인
            │
            └─ 예
                ↓
        규제 조항 번호 병기
        (대응표에서 찾을 수 없으면 `확인 필요`로 표시)
                ↓
        목록의 `규제 직결` 열을 Y로 기록
                ↓
        PR 설명에 예외 사유 작성
        (`확인 필요`가 있으면 5.2 담당자(승민) 언급)
                ↓
        재push 및 CI 확인
                ↓
        일반 PR 리뷰 승인 후 병합
        (`확인 필요`는 병합을 막지 않음, 확정은 5.2 담당자가 별도 진행)
```

## 7. 담당 및 문의

---

- Checkov 규칙 및 GitHub Actions workflow
  - WBS 2.1 담당자: 세진

- 예외 주석 작성, skip-list 행 추가, 규제 직결 시 조항 번호 병기
  - 해당 Terraform 코드를 작성하는 담당자 (WBS 3.0~3.7, 4.3 등)

- `확인 필요` 행의 조항 확정 및 규제 매핑 반영
  - WBS 5.2 담당자: 승민
