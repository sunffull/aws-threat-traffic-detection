# 외부 소프트웨어 고지

## Damn Vulnerable Web Application (DVWA)

CNB 가상은행 실습 웹앱은 DVWA 팀이 개발한 [Damn Vulnerable Web Application](https://github.com/digininja/DVWA)을 기반으로 합니다.

- 원본 버전은 [커밋 `a1978a2fed195acd093010af6395f86a281537ca`](https://github.com/digininja/DVWA/tree/a1978a2fed195acd093010af6395f86a281537ca)입니다.
- [원본 라이선스 고지](https://github.com/digininja/DVWA/blob/a1978a2fed195acd093010af6395f86a281537ca/README.md#license)에 따라 DVWA와 아래 수정본은 GNU General Public License 버전 3 또는 사용자가 선택한 이후 버전(`GPL-3.0-or-later`)으로 배포합니다. [GPL 버전 3 전문](scripts/web/COPYING.txt)을 포함합니다.
- DVWA와 수정본은 상품성 및 특정 목적 적합성에 대한 보증을 포함하여 어떠한 보증도 없이 제공됩니다.

## CNB 수정 내역

CNB 프로젝트 팀은 2026년 11월 17일에 아래 파일을 변경했습니다. 첫 번째 열은 이 저장소의 [scripts/web/](scripts/web/) 기준 경로이고, 두 번째 열은 DVWA 원본 저장소의 경로입니다.

| CNB 파일 | DVWA 원본 | 변경 내용 |
| --- | --- | --- |
| [dvwa-config.php](scripts/web/dvwa-config.php) | `config/config.inc.php.dist` | 설치 시 DB 비밀번호를 넣도록 설정하고 기본 보안 수준을 `low`로 지정 |
| [branding/login.php](scripts/web/branding/login.php) | `login.php` | 로그인 화면을 한국어로 구성하고 실습용 서비스 안내 추가 |
| [branding/index.php](scripts/web/branding/index.php) | `index.php` | 가상은행 홈 화면과 공지사항 구성 |
| [branding/dvwa/includes/dvwaPage.inc.php](scripts/web/branding/dvwa/includes/dvwaPage.inc.php) | `dvwa/includes/dvwaPage.inc.php` | 공통 화면, 메뉴 이름, 하단 안내 변경 |
| [branding/dvwa/css/login.css](scripts/web/branding/dvwa/css/login.css) | `dvwa/css/login.css` | 로그인 화면의 색상과 배치 변경 |
| [branding/dvwa/css/main.css](scripts/web/branding/dvwa/css/main.css) | `dvwa/css/main.css` | 홈 화면과 공통 메뉴의 스타일 변경 |
| [logo.png](scripts/web/branding/dvwa/images/logo.png), [login_logo.png](scripts/web/branding/dvwa/images/login_logo.png) | `dvwa/images/`의 같은 이름 파일 | 기존 이미지를 CNB 팀이 제작한 로고로 교체 |

로고는 PhotoCraft에서 Noto Sans KR 글꼴을 사용해 제작한 PNG 이미지입니다. 이 저장소에 글꼴 파일은 포함하지 않습니다.

## 적용 범위

위의 GPL 고지는 [dvwa-config.php](scripts/web/dvwa-config.php)와 [branding/](scripts/web/branding/) 전체에 적용됩니다. [웹앱 설치 절차](scripts/web/README.md)에 따라 원본 DVWA에 해당 파일을 적용하면 CNB 수정본을 구성할 수 있습니다.

CNB 팀이 독립적으로 작성한 코드, 자동화 설정과 문서에는 [MIT 라이선스](LICENSE)를 적용합니다. 별도로 설치하는 외부 소프트웨어와 라이브러리에는 각각의 라이선스가 적용됩니다.
