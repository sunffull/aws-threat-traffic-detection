---
name: vpn-certificate-server-setup
description: WBS 4.4 VPN 서버에 OpenVPN을 설치하고 사람별 인증서·`.ovpn`으로 접속과 거부를 확인한 뒤 비밀값을 정리하는 절차이며, 저장소 원본 `vpn-setup.sh`를 고치거나 PKI·완성본·`.ovpn`을 저장소·S3·Terraform state·Slack 채널에 올리는 데는 쓰지 않는다.
---

# VPN 인증서 발급과 서버 설정 (WBS 4.4)

## 대상과 실행 범위

VPN 서버(`dmz-vpn-server`, Ubuntu 26.04)에 OpenVPN을 설치하고, 사람별 인증서로 접속하는 절차입니다.
명령은 순서대로 복사해 실행합니다. 오류가 나면 다음 단계로 넘어가지 않고 그 단계부터 확인합니다. 승민 PC에서는 같은 터미널을 유지합니다. Session Manager의 서버 터미널은 별도로 표시했습니다.

문서의 폴더·파일 이름(`cnb-vpn-private`, `pki`, `fake-pki` 등)은 예시입니다. 바꾸면 이후 명령과 코드의 같은 이름도 함께 바꿉니다. 저장소의 `__CA_CERT__` 같은 자리표시자와 OpenVPN 설정 지시어는 바꾸지 않습니다.

| 절  | 담당                           | 시점                      |
| --- | ------------------------------ | ------------------------- |
| 1~4 | 승민                           | 배포 전, 4절은 apply 직후 |
| 5~6 | 승민                           | 4.6 순서2-b               |
| 7   | 팀원 전원(ALB DNS 공유는 승민) | 4.6 순서6                 |
| 8   | 승민                           | 4.6 순서6                 |
| 9   | 세진(준비)                     | 4.4 준비, 4.6 순서6-b     |
| 10  | 승민(서버 교체 apply 포함)     | 문제가 생겼을 때          |
| 11  | 승민·세진·팀원                 | 시연 종료 후 5.3          |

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

### 5. 서버 설정 실행 (승민, Session Manager, 4.6 순서2-b)

Fleet Manager 또는 EC2의 「연결 → Session Manager」에서 VPN 서버가 Online인지 확인합니다. 5~10분 안에 Online이 되지 않으면 EC2 콘솔에서 재부팅하고, 해결되지 않으면 세진과 SSM Agent·통신·역할 권한을 확인해 방식을 다시 정합니다. 설정 실행은 4.6 순서3·4와 병행합니다.

서버에 접속한 터미널에서 실행합니다. Session Manager 세션 로깅(S3·CloudWatch 저장)은 사용하지 않습니다.

```bash
sudo -i
unset HISTFILE
umask 077
```

승민 PC의 완성본을 열고 전체 내용을 아래 heredoc 안에 붙여 넣습니다. CA 개인 키는 붙여 넣지 않습니다.

```bash
cat > /root/vpn-setup.sh <<'VPN_SETUP_UPLOAD_EOF'
# 이 줄 대신 완성본 전체를 붙여 넣습니다.
VPN_SETUP_UPLOAD_EOF
chmod 600 /root/vpn-setup.sh
bash /root/vpn-setup.sh
```

- 프롬프트가 `>`로 남으면 붙여 넣기가 잘린 것입니다. `Ctrl+C`로 중단하고 다시 저장합니다.
- 오류가 나면 표시된 행을 확인해 완성본을 고치고 다시 저장·실행합니다. 재실행 시 기존 VPN 연결이 끊길 수 있습니다.
- `VPN_SETUP_SKIP_CLOUDWATCH_START=1` 옵션은 로컬 VM 전용입니다. EC2에서는 지정하지 않습니다.

### 6. 서비스·로그 확인 (승민, VPN 서버, 4.6 순서2-b 이후)

```bash
systemctl is-active openvpn-server@server
systemctl is-active amazon-cloudwatch-agent
sysctl net.ipv4.ip_forward
sudo sh -c 'head -v /etc/openvpn/server/ccd/*'
systemctl show openvpn-server@server -p DropInPaths -p ExecStart
timedatectl
sudo tail -n 40 /var/log/openvpn/server.log
```

- 두 서비스 모두 `active`
- IP 포워딩 값 `1`, CCD 파일의 CN·IP가 1절과 일치
- 적용된 `ExecStart`에 `--suppress-timestamps`가 없고 새 로그 줄에 날짜·시각 표시

스크립트는 override 작성 뒤 적용된 명령을 조회하고 시각 생략 옵션 잔존·조회 실패·빈 값을 검사합니다. 다른 실행 옵션까지 보존하는 검사는 아니므로 처음 배포할 때 `systemctl cat openvpn-server@server`로 패키지 원본 유닛도 대조합니다. 추가 옵션이 있다면 세진과 검토하며, 패키지 원본 파일은 수정하지 않습니다.

CloudWatch 콘솔에서 `/cnb/vpn`에 로그가 도착하는지 확인합니다. 비어 있으면 에이전트 오류·IAM/KMS 권한·키 정책과 HTTPS 통신을 확인합니다. `active`만으로 전송 성공을 판정하지 않습니다. 현재 JSON은 `timestamp_format`을 지정하지 않았으므로 CloudWatch 이벤트 시각과 메시지 안의 발생 시각을 구분해 기록합니다.

배포할 때마다 아래 결과를 5.2 버전 표용으로 기록합니다.

```bash
date -Is
cat /etc/os-release
openvpn --version | head -n 1
dpkg-query -W -f='${Package}\t${Version}\n' \
  openvpn easy-rsa amazon-cloudwatch-agent
```

### 7. 팀원 접속·경로 확인 (팀원 전원, 4.6 순서6)

ALB DNS는 승민이 확인해 팀에 공유합니다.

```bash
ALB_DNS=$(terraform -chdir="$VPN_REPO_DIR/terraform" output -raw web_server_alb_dns_name)
```

팀원은 받은 `.ovpn`을 본인 PC의 OpenVPN 클라이언트에 가져와 접속합니다. 명령줄 클라이언트는 본인 PC의 파일 경로로 실행합니다. `sudo openvpn`만 찾지 못하면 `command -v openvpn`으로 확인한 절대 경로를 `sudo` 뒤에 씁니다.

따옴표 안을 본인 PC의 실제 `.ovpn` 경로로 바꿉니다.

```bash
sudo openvpn --config "/실제/경로/내파일.ovpn"
```

`Initialization Sequence Completed`가 나오면 그 터미널을 유지하고, 다른 터미널에서 확인합니다. 아래는 Mac 예시이며 다른 OS는 같은 의미의 명령을 씁니다.

```bash
route -n get 10.1.0.10
route -n get 1.1.1.1
curl -k -s -o /dev/null -w '%{http_code}\n' "https://<ALB DNS>/"
```

- 내부망은 VPN 인터페이스(`utun...`), 일반 인터넷은 기존 인터페이스
- 본인 CN에 지정된 고정 IP를 받음
- 앱 설치 뒤에는 `200`, 설치 전에는 `502`·`503`도 허용합니다. NFW flow에서 방화벽 경유를 확인합니다. NFW 기본 통행 룰에 없는 ping은 성공 기준으로 쓰지 않습니다.

순서6의 VPN 접속 증빙으로 다음을 캡처합니다.

- 팀원 1명의 클라이언트 로그(인증서 검증, 고정 IP, 내부망 경로 수신)
- VPN을 끊은 상태에서 ALB 접근이 실패하는 화면
- 관리 대역과 공격 대역의 SSH 결과 차이. 관리 대역 SSH 성공은 웹서버 SSH 키 보관자인 승민이, 공격 대역 SSH 거부는 4.5 시나리오2(민우)와 함께 확보합니다.

### 8. 서버 로그 확인과 설치 사본 삭제 (승민, VPN 서버, 4.6 순서6)

팀원 접속이 이뤄지면 VPN 서버의 Session Manager 터미널에서 확인합니다.

```bash
sudo cat /var/log/openvpn/status.log
sudo tail -n 60 /var/log/openvpn/server.log
```

CN·VPN IP·접속 시각을 확인하고 같은 기록이 `/cnb/vpn`에 도착하는지 봅니다. 상태 파일은 현재 CloudWatch 수집 대상이 아닙니다.

두 서비스가 active이고 정상 접속 1건이 성공하면 **서버 터미널**에서 설치 사본만 삭제합니다. 재설정 원본은 승민 PC에 있으므로 CloudWatch 도착 지연 때문에 사본을 계속 보관할 필요는 없습니다.

```bash
rm -f -- /root/vpn-setup.sh
```

### 9. 가짜 CA 프로필 준비와 거부 확인 (세진 준비, 4.6 순서6-b)

1단계 외부 검증의 준비는 세진 몫입니다.

저장소 밖에 작업 폴더를 만들고 받은 `sejin.ovpn`을 둡니다. `cp` 명령의 첫 번째 경로는 실제 받은 파일 경로로 바꿉니다.

```bash
VPN_FAKE_DIR="$HOME/cnb-vpn-fake"
mkdir -p "$VPN_FAKE_DIR"
chmod 700 "$VPN_FAKE_DIR"
umask 077
cp "/실제/받은파일경로/sejin.ovpn" "$VPN_FAKE_DIR/sejin.ovpn"
```

정상 PKI와 별도인 가짜 PKI를 만듭니다. 시험용 클라이언트 CN은 정상 접속에 사용하는 등록된 CN `sejin`으로 유지합니다.

```bash
(
  export EASYRSA_PKI="$VPN_FAKE_DIR/fake-pki"
  easyrsa init-pki
  EASYRSA_BATCH=1 EASYRSA_REQ_CN=fake-ca easyrsa build-ca nopass
  easyrsa --batch build-client-full sejin nopass
)
```

정상 프로필의 `ca`와 `tls-crypt`는 유지하고, 클라이언트 인증서·키만 바꿉니다. `ca`까지 가짜로 바꾸면 클라이언트가 서버를 먼저 거부해 시험의 의미가 달라집니다. 설정 파일에서 인증서를 지우는 방식도 쓰지 않습니다(클라이언트가 스스로 멈춰 서버 기록이 남지 않습니다).

```bash
python3 - "$VPN_FAKE_DIR" <<'PY_FAKE'
from pathlib import Path
import re
import sys

work = Path(sys.argv[1]).resolve(strict=True)
config = (work / "sejin.ovpn").read_text()
for tag, name in {"cert": "fake-pki/issued/sejin.crt", "key": "fake-pki/private/sejin.key"}.items():
    pattern = rf"<{tag}>\n.*?\n</{tag}>"
    if len(re.findall(pattern, config, flags=re.S)) != 1:
        raise SystemExit(f"오류: {tag} 블록을 확인하세요.")
    content = (work / name).read_text().strip()
    config = re.sub(pattern, lambda match: f"<{tag}>\n{content}\n</{tag}>", config, flags=re.S)
output = work / "sejin-fakeca.ovpn"
output.touch(mode=0o600, exist_ok=True)
output.chmod(0o600)
with output.open("w", encoding="utf-8", newline="\n") as stream:
    stream.write(config)
print("가짜 CA 시험 프로필 생성 완료")
PY_FAKE
```

정상 클라이언트를 `Ctrl+C`로 종료하고 시험 프로필로 접속합니다. Windows 앱을 사용한다면 시험 프로필을 별도로 가져옵니다.

```bash
sudo openvpn --config "$VPN_FAKE_DIR/sejin-fakeca.ovpn" --tls-exit --connect-retry-max 1
```

VPN 서버 터미널에서 새 인증 실패 기록을 확인합니다.

```bash
sudo tail -n 60 /var/log/openvpn/server.log
```

`VERIFY ERROR`·`unknown CA`·`TLS handshake failed` 등 서버의 인증서 거부를 확인합니다. 클라이언트 자동 종료나 단순 timeout만으로 판정하지 않습니다. 클라이언트 실패 화면, `/cnb/vpn` 실패 로그, 같은 시각·출발지의 Flow Logs UDP 1194 ACCEPT를 함께 남깁니다. 가짜 CA 개인 키는 서버에 보내지 않습니다.

### 10. 설정 수정·재설치 (문제가 생겼을 때)

Session Manager에서 오류를 확인하고 승민 PC의 완성본도 같이 고칩니다.

- 로그에 시각이 없으면 적용된 `ExecStart`·새 로그·서버 시간대를 확인합니다.
- 접속이 거부되면 CN과 CCD 파일명의 대소문자, tls-crypt 키 일치, 서버 로그의 거부 사유를 확인합니다.
- 접속은 되는데 화면이 안 뜨면(timeout) 2.0 확인 목록과 4.6 사전 점검의 반환 경로·source/dest check·NFW 기본 통행 룰을 봅니다.

서버 교체가 필요하면 승민이 보관 중인 실제 배포용 tfvars로 실행합니다. `$HOME/cnb-demo.tfvars`는 실제 파일 경로로 바꿉니다.

```bash
terraform -chdir="$VPN_REPO_DIR/terraform" apply -var-file="$HOME/cnb-demo.tfvars" -replace=module.demilitarized_zone.aws_instance.vpn_server
```

승민은 새 서버가 Online이 되면 5·6절을 다시 실행하고 팀원이 7절의 접속을 다시 확인합니다. EIP가 그대로면 `.ovpn`은 다시 배포하지 않습니다.

## 확인

확인 명령은 실행 순서를 지키기 위해 각 절 안에 있습니다.

| 확인 대상 | 위치 |
| --- | --- |
| 도구 실행 경로 | 1절 `command -v` |
| 인증서·키 파일 생성 | 2절 「인증서·키 파일 생성 확인」 |
| 설치 완성본 문법과 `CLIENT_CNS`·`CLIENT_IPS` | 3절 |
| 서비스·로그와 버전 기록 | 6절 |
| 팀원 접속·경로와 VPN 접속 증빙 | 7절 |
| 서버 접속 기록과 `/cnb/vpn` 도착 | 8절 |
| 가짜 CA 거부 | 9절 |

## 정리

### 11. 비밀값 정리 (시연 종료 후, WBS 5.3)

시연이 끝나면 아래 파일을 각자 삭제합니다. 정리 업무 자체는 5.3(승민)이 확인합니다.

- 승민 PC: 정상 `pki/` 전체(CA 개인 키 포함), 따로 둔 `tls-crypt.key`, 완성본 `vpn-setup.sh`, 사람별 `.ovpn`, 별도 복사본
- 세진 PC: 가짜 PKI 전체와 시험용 `.ovpn`, 받은 본인 `.ovpn`
- 팀원 PC: 받은 `.ovpn`

서버의 서비스용 키는 동작 중에 지우지 않고 4.6 순서24의 EC2·EBS 정리 때 함께 제거됩니다.

## 한계와 확인 범위

로컬 VM(UTM, Ubuntu Server 26.04.1)에서 확인한 것은 다음과 같습니다.

- 설치와 재실행(CloudWatch 시작 생략 옵션 사용)
- 정상 접속, 고정 IP, split tunnel
- 미등록 CN 거부, 가짜 CA 거부
- 스크립트의 로그 시각 override 자동 생성·적용

다른 네 명은 CCD 내용만 확인했고 실제 접속은 `sejin`으로 시험했습니다. 로컬 라우팅 결과를 AWS 내부망 도달 검증으로 해석하지 않습니다.

AWS에 배포한 VPN 서버에서는 가짜 CA 거부, 미등록 CN 거부, tls-crypt 키 없는 접속 차단을 시험하지 않았습니다. 9절은 같은 거부를 AWS에서 확인할 때의 절차입니다.

EC2에 실제 배포해야 확인할 수 있는 것은 다음과 같습니다.

- Session Manager 접속과 Fleet Manager Online
- CloudWatch 에이전트 적용과 `/cnb/vpn` 로그 도착(KMS 권한 포함)
- 내부망 방향 통신, TGW·NFW 경유, VPN 출발지 IP 보존, Flow Logs 증빙
- 패키지 원본 `ExecStart`와 실제 패키지 버전
