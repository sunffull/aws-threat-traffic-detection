---
name: vpn-certificates
description: WBS 4.4 VPN 서버와 팀원별 인증서를 발급하고 배포 직후 VPN 서버의 공인 IP로 개인별 접속 프로필을 만드는 절차다.
---

# 5단계. VPN 인증서 발급과 접속 프로필 생성

이 문서는 팀원이 각자의 인증서로 시연 환경에 접속할 수 있도록 VPN 서버용 인증서와 팀원별 인증서를 발급하는 절차를 안내합니다. 인증서와 키를 사용해 서버 설치 파일과 팀원별 접속 프로필(`.ovpn`)을 만드는 방법도 다룹니다.

## 대상과 실행 범위

배포 담당자(승민)는 배포 전에 1~3절에 따라 인증서와 서버 설치 파일을 준비합니다. `terraform apply` 직후에는 4절에서 VPN 서버의 공인 IP를 확인하고 접속 프로필을 만듭니다. 이 문서의 명령은 승민 PC의 같은 터미널에서 실행합니다.

문서의 폴더·파일 이름(`cnb-vpn-private`, `pki` 등)은 예시입니다. 바꾸면 이후 명령과 코드의 같은 이름도 함께 바꿉니다. 저장소의 `__CA_CERT__` 같은 자리표시자와 OpenVPN 설정 지시어는 바꾸지 않습니다.

CA 개인 키는 승민 PC에만 둡니다. PKI·완성본·`.ovpn`은 저장소 밖에서 만들고, S3·Terraform state·Slack 채널에 올리지 않습니다.

## 사전 조건

OpenSSL·Easy-RSA 3·OpenVPN·Python 3와 Bash 셸을 준비합니다. Windows는 필요한 도구를 설치한 WSL 또는 Git Bash에서 실행합니다. PKI 생성과 파일 검사에는 같은 환경의 경로를 사용합니다.

| 파일                     | 용도                                                          |
| ------------------------ | ------------------------------------------------------------- |
| `vpn-setup.sh`           | 인증서·키 자리가 비어 있는 설치 틀. 저장소의 원본은 그대로 둠 |
| 저장소 밖 `vpn-setup.sh` | 서버 인증서·키를 넣은 완성본. 승민 PC에서 보관                |
| 사람별 `.ovpn`           | 팀원에게 개별 전달할 클라이언트 설정. 개인 키 포함            |

## 절차

### 1. 작업 폴더와 CN·고정 IP 준비 (승민 PC, 배포 전)

저장소 루트에서 아래를 실행합니다. 병합 뒤 승민 PC는 새로 clone해 LF 설정을 적용합니다.

```bash
VPN_REPO_DIR=$(git rev-parse --show-toplevel)
VPN_WORK_DIR="$HOME/cnb-vpn-private"
mkdir -p "$VPN_WORK_DIR"
chmod 700 "$VPN_WORK_DIR"
umask 077
```

도구가 실행되는지 확인합니다. 네 명령의 경로가 모두 출력되면 다음 절로 넘어갑니다. `command not found`가 나오면 도구 설치와 PATH를 확인하고, 필요하면 이후 명령의 `easyrsa`·`openvpn` 자리에 실제 실행 파일의 절대 경로를 씁니다.

```bash
command -v python3 openssl easyrsa openvpn
```

사람별 CN·고정 IP는 아래 값으로 확정했습니다. 아래 CN으로 인증서를 발급하며, 저장소 틀의 `CLIENT_CNS`·`CLIENT_IPS`에는 이미 같은 값이 반영되어 있습니다.

| 사람 | 대역 | CN       | 고정 IP   |
| ---- | ---- | -------- | --------- |
| 승민 | 관리 | seungmin | 10.8.0.10 |
| 해찬 | 관리 | haechan  | 10.8.0.11 |
| 세진 | 공격 | sejin    | 10.8.1.10 |
| 도훈 | 공격 | dohun    | 10.8.1.11 |
| 민우 | 공격 | minwoo   | 10.8.1.12 |

- 배열은 앞 2명이 관리 대역, 뒤 3명이 공격 대역이어야 합니다.
- 인증서 CN은 표의 값과 대소문자까지 같게 발급합니다. CCD 파일명도 같은 CN을 사용합니다.
- 고정 IP는 표의 확정값을 사용합니다.
- 아래 발급 명령과 4절의 프로필 생성 목록도 확정된 CN을 사용하므로, 완성본의 배열을 따로 편집할 필요가 없습니다.

### 2. 인증서와 키 발급 (승민 PC, 배포 전 1회)

작업 폴더로 이동하고 정상 PKI 경로를 지정합니다. 이미 발급한 PKI가 있으면 `init-pki`·`build-ca`를 다시 실행하지 않고 기존 자료를 사용합니다. CA 이름 입력을 요청하면 구분하기 쉬운 이름을 정합니다.

```bash
cd "$VPN_WORK_DIR"
export EASYRSA_PKI="$VPN_WORK_DIR/pki"
easyrsa init-pki
easyrsa build-ca
```

CA 키 암호를 설정합니다. 아래 명령에서 서명을 요청할 때 같은 암호를 입력합니다. 서버 키는 서비스에서 읽을 수 있도록 암호 없이 발급합니다.

```bash
easyrsa build-server-full server nopass
easyrsa build-client-full seungmin nopass
easyrsa build-client-full haechan nopass
easyrsa build-client-full sejin nopass
easyrsa build-client-full dohun nopass
easyrsa build-client-full minwoo nopass
openvpn --genkey tls-crypt "$VPN_WORK_DIR/tls-crypt.key"
```

서버 CN을 `server`에서 바꾸면 3·4절의 입력 경로와 `verify-x509-name`도 맞춥니다.

#### 인증서·키 파일 생성 확인

다음 파일이 있어야 합니다. `pki/private/ca.key`는 서버로 보내지 않습니다. 클라이언트 키도 암호 없이 발급했으므로 `.ovpn` 전달·보관에 주의합니다.

```bash
ls pki/ca.crt pki/issued/server.crt pki/private/server.key tls-crypt.key
ls pki/issued/{seungmin,haechan,sejin,dohun,minwoo}.crt
ls pki/private/{seungmin,haechan,sejin,dohun,minwoo}.key
```

### 3. 설치 완성본 생성·검사 (승민 PC, 배포 전)

저장소 틀의 네 자리만 치환해 작업 폴더에 완성본을 만듭니다. 저장소 원본은 수정하지 않습니다. 파일은 LF로 저장됩니다.

```bash
python3 - "$VPN_REPO_DIR" "$VPN_WORK_DIR" <<'PY_SETUP'
from pathlib import Path
import re
import sys

repo = Path(sys.argv[1]).resolve(strict=True)
work = Path(sys.argv[2]).resolve(strict=True)
if work == repo or repo in work.parents:
    raise SystemExit("오류: 작업 폴더는 저장소 밖에 두세요.")
script = (repo / "scripts/vpn/vpn-setup.sh").read_text()
inputs = {
    "__CA_CERT__": "pki/ca.crt",
    "__SERVER_CERT__": "pki/issued/server.crt",
    "__SERVER_KEY__": "pki/private/server.key",
    "__TLS_CRYPT_KEY__": "tls-crypt.key",
}
for marker, name in inputs.items():
    if script.count(marker) != 1:
        raise SystemExit(f"오류: 자리표시 확인 필요: {marker}")
    content = (work / name).read_text().strip()
    if not content:
        raise SystemExit(f"오류: 빈 입력 파일: {name}")
    script = script.replace(marker, content)
if len(re.findall(r"-----BEGIN [A-Z ]*PRIVATE KEY-----", script)) != 1:
    raise SystemExit("오류: 개인 키 블록이 1개(서버 키)여야 합니다.")
output = work / "vpn-setup.sh"
output.touch(mode=0o600, exist_ok=True)
output.chmod(0o600)
with output.open("w", encoding="utf-8", newline="\n") as stream:
    stream.write(script)
print("완성본 생성:", output)
PY_SETUP
bash -n "$VPN_WORK_DIR/vpn-setup.sh"
```

개인 키 블록 개수 검사는 CA 키가 아니라는 증명이 아닙니다. 입력 원본은 반드시 `pki/private/server.key`로 유지합니다. 생성된 완성본의 `CLIENT_CNS`·`CLIENT_IPS`가 1절의 확정값과 일치하는지 확인합니다.

여기까지 마치면 이 터미널을 열어 두고 별도 터미널에서 [6단계 관리형 탐지 서비스 설정](step6_detection-setup.md)과 [7단계 배포용 Terraform 변수 설정](step7_demo-tfvars.md)을 순서대로 진행합니다. 배포가 끝나면 이 터미널로 돌아옵니다.

### 4. EIP 확인과 사람별 .ovpn 생성 (승민 PC, apply 직후)

승민이 apply를 마치면 EIP를 확인합니다. Terraform 작업 폴더는 해당 환경의 backend와 자격 증명이 준비되어 있어야 합니다. 콘솔에서 EIP를 확인해 변수에 직접 넣어도 됩니다.

```bash
VPN_EIP=$(terraform -chdir="$VPN_REPO_DIR/terraform" output -raw vpn_server_public_ip)
printf 'VPN EIP: %s\n' "$VPN_EIP"
```

EIP가 올바른 IPv4 주소인지 확인한 뒤 사람별 파일을 생성합니다.

```bash
python3 - "$VPN_WORK_DIR" "$VPN_EIP" <<'PY_PROFILES'
from pathlib import Path
import ipaddress
import sys

work = Path(sys.argv[1]).resolve(strict=True)
address = str(ipaddress.IPv4Address(sys.argv[2]))
base = f"""client
dev tun
proto udp
remote {address} 1194
nobind
persist-key
persist-tun
remote-cert-tls server
verify-x509-name server name
tls-version-min 1.2
data-ciphers AES-256-GCM:AES-128-GCM
verb 3
"""
for cn in ("seungmin", "haechan", "sejin", "dohun", "minwoo"):
    config = base
    files = {
        "ca": work / "pki/ca.crt",
        "cert": work / f"pki/issued/{cn}.crt",
        "key": work / f"pki/private/{cn}.key",
        "tls-crypt": work / "tls-crypt.key",
    }
    for tag, path in files.items():
        config += f"\n<{tag}>\n{path.read_text().strip()}\n</{tag}>\n"
    output = work / f"{cn}.ovpn"
    output.touch(mode=0o600, exist_ok=True)
    output.chmod(0o600)
    with output.open("w", encoding="utf-8", newline="\n") as stream:
        stream.write(config)
    print("생성:", output.name)
PY_PROFILES
```

`.ovpn` 파일 안의 인증서 CN은 서버 `CLIENT_CNS`·CCD 파일명과 일치해야 합니다. 서버 인증서 CN을 `server`가 아닌 값으로 발급했다면 생성 코드의 `verify-x509-name server name`도 맞춥니다.

`.ovpn`은 본인에게 개별 전달하고 채널에 올리지 않습니다.

EIP까지 destroy한 뒤 다시 배포한 날에는 이 절을 다시 실행하고 배포합니다. EC2만 replace하여 같은 EIP를 다시 연결했다면 재배포할 필요가 없습니다.

## 확인

| 확인 대상 | 위치 |
| --- | --- |
| 도구 실행 경로 | 1절 `command -v` |
| 인증서·키 파일 생성 | 2절 「인증서·키 파일 생성 확인」 |
| 설치 완성본 문법과 `CLIENT_CNS`·`CLIENT_IPS` | 3절 |
| VPN 서버 공인 IP와 개인별 `.ovpn` 생성 결과 | 4절 |

이후 [VPN 서버 설정과 접속 확인](../scripts/vpn/README.md)의 5절부터 진행합니다.

## 정리

시연 종료 후 WBS 5.3에서 [VPN 비밀값 정리 절차](../scripts/vpn/README.md#정리)에 따라 담당자와 팀원별로 인증서, 개인 키, 접속 프로필과 복사본을 삭제합니다.
