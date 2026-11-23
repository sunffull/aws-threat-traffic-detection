# WBS 4.4 VPN 인증서 발급·서버 설정 절차

- **작성자**: 김세진
- **대상 독자**: 도승민 님
- **작성일**: 2026-11-23
- **작성 기준**: UTM VM 검증 결과(정상·미등록 CN·가짜 CA 3건 통과, 로그 시각 자동 설정 재시험 통과)와 vpn-setup.sh 현재 버전

## 지킬 원칙

- CA 개인 키는 조장 PC에서만 다룬다. S3, Terraform state, 서버, 저장소, Slack 어디에도 올리지 않는다.
- 완성본 vpn-setup.sh와 .ovpn은 저장소 폴더 밖에 둔다. 두 파일에 개인 키가 들어 있다.
- 완성본은 LF로 저장하고 실행 전에 파일 전체를 검사한다. CRLF가 섞이면 입력 검사에 도달하기 전에 셸 오류가 날 수도 있다.
- .ovpn은 채널에 올리지 않고 본인에게 개별 전달한다.
- 서버에서 PKI를 만들거나 .ovpn을 발급하지 않는다.

## 1. 사전 확정: CN과 고정 IP

아래는 스크립트 기본값이며 제안값이다. 실제 발급 전에 팀에서 확정한다.

| 사람 | 대역 | CN(제안) | 고정 IP(제안) |
| ---- | ---- | -------- | ------------- |
| 승민 | 관리 | seungmin | 10.8.0.10     |
| 해찬 | 관리 | haechan  | 10.8.0.11     |
| 세진 | 공격 | sejin    | 10.8.1.10     |
| 도훈 | 공격 | dohun    | 10.8.1.11     |
| 민우 | 공격 | minwoo   | 10.8.1.12     |

- **CN은 인증서의 Common Name과 대소문자까지 같아야 한다.** 서버는 CN과 같은 이름의 파일이 없으면 접속을 거부한다(ccd-exclusive).
- CN은 영문·숫자·밑줄·하이픈만 쓰고 첫 글자는 영문 또는 숫자로 한다.
- 스크립트의 `CLIENT_CNS`와 `CLIENT_IPS` 배열은 **앞 2명이 관리 대역(10.8.0.x), 뒤 3명이 공격 대역(10.8.1.x)** 이어야 한다. 순서가 바뀌면 스크립트가 중단한다.
- IP 끝자리는 2~254이며 중복되면 안 된다.

## 2. PKI 만들기 (조장 PC)

작업 폴더는 저장소 밖에 만든다. 아래 명령은 조장 PC에 OpenVPN과 Easy-RSA 3를 준비하고, 압축을 푼 Easy-RSA의 `easyrsa` 실행 파일이 있는 폴더로 이동한 상태를 전제로 한다. Homebrew 설치처럼 실행 명령이 `easyrsa`라면 `./easyrsa`를 그 명령으로 바꾼다. `openvpn`도 PATH에서 실행 가능해야 한다. CN은 확정한 값으로 바꾼다.

정상 PKI 경로를 현재 작업 폴더의 `pki`로 명시한다. 이미 운영 CA가 있으면 `init-pki`로 덮어쓰지 않고 기존 PKI를 사용한다.

```bash
umask 077
export EASYRSA_PKI="$PWD/pki"
./easyrsa init-pki
./easyrsa build-ca                         # CA 키 암호를 설정하는 것을 권장
./easyrsa build-server-full server nopass  # 서버 키는 암호 없음(서비스용)
./easyrsa build-client-full seungmin nopass
./easyrsa build-client-full haechan nopass
./easyrsa build-client-full sejin nopass
./easyrsa build-client-full dohun nopass
./easyrsa build-client-full minwoo nopass
openvpn --genkey tls-crypt tls-crypt.key
```

- 서버 키는 암호가 없어야 한다. 스크립트가 암호 없는 키만 처리한다.
- 클라이언트 키를 암호 없이 두면 .ovpn이 유출됐을 때 바로 접속될 수 있다. 이 위험은 5.2 잔여 위험(VPN 인증서 유출)에 이미 적혀 있다. 암호를 걸면 접속할 때마다 입력이 필요하다.
- CA 개인 키(`pki/private/ca.key`)는 이 PC 밖으로 내보내지 않는다.

### 가짜 CA 인증서 (1단계 외부 검증용)

정상 PKI와 **다른 폴더**에 별도 PKI를 만든다. 인증서의 CN은 정상 CN과 같게(예: sejin) 둔다. 그래야 "CN은 맞지만 CA가 다르다"는 시험이 된다.

```bash
(
  export EASYRSA_PKI="$PWD/fake-pki"
  ./easyrsa init-pki
  EASYRSA_BATCH=1 EASYRSA_REQ_CN=fake-ca ./easyrsa build-ca nopass
  ./easyrsa --batch build-client-full sejin nopass
)
```

괄호 안에서만 가짜 PKI 경로를 사용하므로 명령이 끝나면 정상 PKI 경로가 유지된다. 가짜 CA의 개인 키는 서버에 넣지 않는다.

## 3. vpn-setup.sh 완성본 만들기

병합 뒤 apply 실행자 PC는 저장소를 새로 clone해 `.gitattributes`의 LF 설정을 적용한다. 기존 clone에서 pull만 하는 것으로 작업 파일의 줄바꿈이 모두 바뀐다고 가정하지 않는다.

1. 저장소의 틀을 **저장소 밖**으로 복사한다. 저장소 안의 파일은 고치지 않는다.
2. 아래 4개 자리를 각각 파일 내용으로 바꾼다. 인증서·개인 키는 PEM, tls-crypt 키는 OpenVPN 키 파일 형식이며 BEGIN·END 줄을 포함한다. 줄바꿈은 LF로 저장한다.

| 자리                | 넣을 내용                                             |
| ------------------- | ----------------------------------------------------- |
| `__CA_CERT__`       | 정상 CA 인증서 (`pki/ca.crt`)                         |
| `__SERVER_CERT__`   | 서버 인증서 (`pki/issued/server.crt`)                 |
| `__SERVER_KEY__`    | 서버 개인 키 (`pki/private/server.key`, 암호 없는 것) |
| `__TLS_CRYPT_KEY__` | tls-crypt 키 전체 (BEGIN·END 줄 포함)                 |

- easy-rsa의 인증서 파일에는 설명 텍스트가 앞에 붙어 있다. PEM만 뽑으려면 다음을 쓴다.

```bash
openssl x509 -in pki/ca.crt
openssl x509 -in pki/issued/server.crt
```

3. `CLIENT_CNS`와 `CLIENT_IPS`를 1번에서 확정한 값으로 고친다.
4. 저장소 루트에서 아래를 실행한다. `VPN_SETUP_FILE`은 실제 완성본의 절대 경로로 바꾼다. Python 3가 필요하다.

```bash
VPN_REPO_ROOT=$(git rev-parse --show-toplevel)
VPN_SETUP_FILE="/실제/저장소밖/경로/vpn-setup.sh"
chmod 600 "$VPN_SETUP_FILE"
python3 - "$VPN_REPO_ROOT" "$VPN_SETUP_FILE" <<'PY_CHECK'
from pathlib import Path
import sys

repo = Path(sys.argv[1]).resolve(strict=True)
output = Path(sys.argv[2]).resolve(strict=True)
if output == repo or repo in output.parents:
    raise SystemExit("오류: 완성본은 저장소 밖에 두세요.")
data = output.read_bytes()
if b"\r" in data:
    raise SystemExit("오류: CR 문자가 있습니다. LF로 저장하세요.")
markers = (b"__CA_CERT__", b"__SERVER_CERT__", b"__SERVER_KEY__", b"__TLS_CRYPT_KEY__")
if any(marker in data for marker in markers):
    raise SystemExit("오류: 입력하지 않은 인증서·키 자리가 있습니다.")
print("저장소 밖 경로·LF·자리표시 검사 통과:", output)
PY_CHECK
bash -n "$VPN_SETUP_FILE"
```

검사가 실패하면 고친 뒤 다시 검사한다. `git status`에는 ignore된 파일도 표시되지 않으므로 저장소 밖 위치를 확인하는 수단으로 사용하지 않는다.

5. 삽입한 개인 키의 원본이 **`pki/private/server.key`인지 확인**한다. CA 키(`pki/private/ca.key`)와 클라이언트 키는 넣지 않는다. `CA PRIVATE`·`ca.key` 문자열을 grep하는 것만으로 CA 개인 키 미포함을 보장할 수는 없다.

스크립트도 빈 자리와 인증서·키 값의 CR 문자를 검사하지만, 이 검사가 파일 전체의 LF 저장 확인을 대신하지는 않는다.

## 4. .ovpn 만들기와 전달

배포일(예행·시연일)마다 apply 직후에 새로 만든다. destroy 뒤 다시 apply하면 EIP가 바뀌기 때문이다. 하루 안에서는 주소가 바뀌지 않는다.

1. apply가 끝나면 `terraform output` 또는 콘솔에서 VPN 서버의 EIP를 확인한다.
2. 사람마다 아래 틀로 .ovpn을 만든다. 사람별로 바뀌는 것은 `<cert>`와 `<key>`뿐이다.

```
client
dev tun
proto udp
remote <EIP> 1194
nobind
persist-key
persist-tun
remote-cert-tls server
verify-x509-name server name
tls-version-min 1.2
data-ciphers AES-256-GCM:AES-128-GCM
verb 3
<ca>
정상 CA 인증서의 전체 PEM 내용
</ca>
<cert>
그 사람의 인증서의 전체 PEM 내용
</cert>
<key>
그 사람의 개인 키의 전체 PEM 내용
</key>
<tls-crypt>
서버와 같은 tls-crypt 키 전체 내용
</tls-crypt>
```

태그·본문·닫는 태그는 반드시 각각 별도 줄로 둔다. 위 설명 문구는 실제 BEGIN·END를 포함한 파일 내용으로 교체한다. `verify-x509-name server name`은 서버 인증서 CN을 `server`로 발급한 기준이다. 다른 CN으로 발급하면 이 값도 맞춘다.

3. 만든 파일을 본인에게 개별 전달한다. 개인 키가 들어 있으니 Slack 채널에 올리지 않는다. 구체적인 전달 수단은 이 문서에서 정하지 않았으니 팀에서 정한다.

가짜 CA 시험용 프로필은 별도로 만든다. `<cert>`와 `<key>`만 가짜 CA의 sejin 것으로 바꾸고, **`<ca>`는 정상 CA, `<tls-crypt>`는 정상 키를 그대로 둔다.** `<ca>`까지 가짜로 바꾸면 클라이언트가 서버를 먼저 거부해서 시험의 의미가 달라진다. 설정 파일에서 인증서를 지우는 방식도 쓰지 않는다(클라이언트가 스스로 멈춰서 서버 기록이 남지 않는다).

## 5. 서버 설정 실행 (시연일 순서2-b, 약 10분)

순서3·4와 병행한다. 같은 시간에 EIP를 확인해 4번의 .ovpn을 만든다.

1. apply 뒤 Systems Manager Fleet Manager(또는 EC2 콘솔 「연결」의 Session Manager 탭)에서 VPN 서버가 **Online**인지 본다.
2. 5~10분 안에 Online이 되지 않으면 EC2 콘솔에서 인스턴스를 재부팅한다(Terraform 변경 없음). 그래도 안 되면 세진·승민이 SSM Agent와 통신·역할 권한을 확인하고 접속 방식을 다시 정한다.
3. 접속하면 먼저 root로 들어가고 셸 기록을 끈다. 기본 셸이 sh이므로 순서가 중요하다.

```bash
sudo -i
unset HISTFILE
umask 077
```

4. 저장소 밖 완성본 전체를 아래 방식으로 붙여 넣는다.

```bash
cat > /root/vpn-setup.sh <<'VPN_SETUP_UPLOAD_EOF'
# 이 줄 대신 완성본 전체를 붙여 넣습니다.
VPN_SETUP_UPLOAD_EOF
chmod 600 /root/vpn-setup.sh
bash /root/vpn-setup.sh
```

- 붙여 넣기가 잘리면 구분자가 닫히지 않아 프롬프트가 `>`로 남는다. 이때는 중단하고 다시 한다.
- Session Manager 세션 로깅은 켜지 않는다. 켜면 붙여 넣은 서버 키가 로그에 남는다.
- 스크립트는 첫 오류에서 멈추고 `설치 실패: 스크립트 N행`을 출력한다. 오류를 고친 뒤 같은 명령으로 다시 실행해도 된다(같은 결과가 되도록 만들어져 있다).
- 재실행하면 서비스가 재시작되어 접속 중인 연결이 끊길 수 있다.
- **`VPN_SETUP_SKIP_CLOUDWATCH_START` 변수는 EC2에서 쓰지 않는다.** 로컬 VM 시험 전용이다. 쓰면 설정 적용·시작을 건너뛰고 미검증 경고와 로컬 완료 메시지가 출력되므로 AWS 로그 전송 성공으로 판정하지 않는다.

## 6. 실행 후 확인과 설치 사본 삭제

서버에서 확인한다.

```bash
systemctl status openvpn-server@server --no-pager
systemctl status amazon-cloudwatch-agent --no-pager
sysctl net.ipv4.ip_forward
systemctl show openvpn-server@server -p DropInPaths -p ExecStart
timedatectl
tail -n 40 /var/log/openvpn/server.log
sh -c 'head -v /etc/openvpn/server/ccd/*'     # CN별 ifconfig-push 줄
```

- 스크립트 7번이 해당 인스턴스의 `override.conf`를 생성하고 `daemon-reload` 후 OpenVPN을 시작한다. 적용된 `ExecStart`에는 `--suppress-timestamps`가 없어야 하며, 새 `server.log` 줄에 날짜·시각이 있어야 한다. `systemctl cat`에는 원본과 override가 모두 나오므로 원본 줄만 보고 실패로 판단하지 않는다. 원본 패키지 유닛은 직접 수정하지 않는다.
- VM에서는 기존 수동 override를 치운 뒤 스크립트를 재실행해 자동 생성과 시각 표시를 재확인했다. EC2에서도 새 로그로 확인한다. 시간대는 `timedatectl`·`date -Is`로 확인해 증빙에 기록한다.
- 에이전트가 active여도 로그 전송 성공은 보장되지 않는다. CloudWatch `/cnb/vpn`에 기록이 실제로 도착하는지 콘솔에서 본다. 비어 있으면 쓰기 역할의 KMS 문장과 키 정책의 logs 서비스 문장부터 본다(4.6 사전 점검의 대응 절차).
- 예행·시연일 각각 다음 결과를 5.2 소프트웨어·버전 표용으로 기록한다.

```bash
date -Is
cat /etc/os-release
openvpn --version | head -n 1
dpkg-query -W -f='${Package}\t${Version}\n' openvpn easy-rsa amazon-cloudwatch-agent
```

**설치 사본 삭제.** 서비스가 active이고 팀원 접속이 1건 성공한 것을 본 뒤에 서버의 설치 사본만 지운다.

```bash
rm -f -- /root/vpn-setup.sh
```

- 키가 중복 포함된 사본을 줄이는 조치이며, 저장장치에서의 완전 삭제를 보장하지는 않는다. 서버 쪽 키는 EBS 삭제로 최종 파기된다.
- 서비스에 필요한 `/etc/openvpn/server/server.key`와 `tls-crypt.key`는 지우지 않는다.
- 재실행에 필요한 원본은 조장 PC의 저장소 밖에 유지한다.

## 7. 접속 확인과 증빙 (시연일 순서6, 6-b)

팀원 전원이 각자 접속한 뒤 확인한다.

| 확인                                                       | 기대 결과                                                             |
| ---------------------------------------------------------- | --------------------------------------------------------------------- |
| 접속                                                       | `Initialization Sequence Completed`, 지정한 고정 IP 할당              |
| 경로                                                       | 10.1.0.0/16만 터널로 추가되고 기본 경로는 그대로                      |
| ALB 주소로 curl(https, 자체 서명이라 `-k` 또는 `--cacert`) | 앱 설치 뒤 200. 설치 전이나 예행에서는 502·503이 정상                 |
| 방화벽 경유                                                | **통신이 된다고 성공이 아니다.** NFW flow 로그에 기록이 남는지로 판정 |
| ping                                                       | 막히는 것이 정상(통행 룰에 없음)                                      |

순서6의 VPN 접속 증빙으로 다음을 남긴다.

- 팀원 1명의 클라이언트 로그(인증서 검증, 고정 IP 할당, 내부망 경로 수신)
- `/cnb/vpn`의 해당 접속 기록(인증서 이름·IP)
- VPN을 끊은 상태에서 ALB 접속이 실패하는 화면
- 관리 대역(승민)과 공격 대역의 SSH 결과 차이

**순서6-b 1단계 외부 검증.** 가짜 CA 프로필로 접속해 거부되는 장면을 남긴다. 증빙은 세 가지다.

- 클라이언트 실패 화면. 기본 클라이언트는 TLS 실패 뒤 기다리거나 재시도할 수 있다. 한 번만 시험하고 종료하려면 실행 명령에 `--tls-exit --connect-retry-max 1`을 추가한다. 자동 종료 여부만으로 접속 거부를 판정하지 않는다.
- `/cnb/vpn`의 인증서 검증 실패 기록
- 같은 시각·출발지의 Flow Logs UDP 1194 ACCEPT(네트워크는 통과했고 인증에서 막혔다는 뜻)

## 8. 문제가 생겼을 때

| 증상                                | 확인할 것                                                                                                                                       |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| 접속은 되는데 화면이 안 뜸(timeout) | 10.8.0.0/16 복귀 경로 3곳(내부망 Private RT, TGW RT-firewall, DMZ TGW 연결 서브넷 RT), 서버 EC2의 source/dest check 해제, NFW 기본 통행 룰 그룹 |
| 접속 거부                           | CN과 ccd 파일 이름의 대소문자 일치, tls-crypt 키 일치, 서버 로그의 거부 사유                                                                    |
| Online이 안 됨                      | 5~10분 대기, 재부팅, Fleet Manager에서 확인                                                                                                     |
| 스크립트 중단                       | 출력된 행 번호의 오류를 고치고 재실행                                                                                                           |

설정을 고칠 때는 Session Manager로 접속해 고치고, 조장 PC의 완성본도 같이 고친다. 서버를 다시 만들어야 할 때는 다음 순서로 한다(약 15분). 아래 apply는 Infra-admin 실행자가 수행하며, tfvars 경로는 실제 파일 경로로 바꾼다.

```bash
terraform apply -var-file="시연일.tfvars" -replace=module.demilitarized_zone.aws_instance.vpn_server
```

이어서 5번의 스크립트를 다시 실행한다. EIP는 별도 리소스라 주소가 그대로여서 .ovpn을 다시 나눠줄 필요가 없다. 설정 실패 여부는 세션 화면 출력, `systemctl status openvpn-server@server`, `/cnb/vpn` 로그로 본다.

## 9. 시연 종료 후 파기 (5.3)

- 조장 PC: CA 개인 키, 서버 키, 완성본 vpn-setup.sh(서버 인증서·키·tls-crypt 키 포함), 가짜 CA 폴더를 파기한다.
- 팀원 PC: 받은 .ovpn을 삭제하도록 안내한다.
- 서버 쪽 사본은 4.6 순서24의 EC2·EBS 삭제로 함께 파기된다.

## 10. 체크리스트

- [ ] CN·고정 IP 확정, 앞 2명이 관리 대역
- [ ] CA·서버·사람별 인증서, tls-crypt 키 발급
- [ ] 가짜 CA 인증서 발급(정상 CN과 같은 CN)
- [ ] 완성본 vpn-setup.sh: 빈 자리 없음, CA 개인 키 없음, LF, 저장소 밖
- [ ] 배포일마다 EIP 확인 후 .ovpn 새로 생성, 개별 전달
- [ ] Online 확인 후 서버 설정 실행, 서비스 active 확인
- [ ] 로그 시각 override 자동 생성·적용 및 새 로그 시각·시간대 확인
- [ ] `/cnb/vpn`에 기록 도착 확인
- [ ] 접속 1건 성공 후 `/root/vpn-setup.sh` 삭제
- [ ] 순서6 증빙 4종, 순서6-b 증빙 3종 확보
- [ ] 버전 정보 기록(예행·시연일 각각)
- [ ] 종료 후 CA 개인 키·완성본·가짜 CA·.ovpn 파기

## 부록 A. 세진 VM 시험에서 확인된 것과 아닌 것

UTM x86_64 에뮬레이션의 Ubuntu Server 26.04.1 LTS amd64에서 세 가지를 시험했고 모두 예상대로였다. Mac OpenVPN 클라이언트는 2.7.9다.

| 시험                                   | 결과                                                                                               |
| -------------------------------------- | -------------------------------------------------------------------------------------------------- |
| 정상 인증서 접속                       | `sejin` 접속 성공, 고정 IP `10.8.1.10`, 내부망은 VPN·일반 인터넷은 기존 경로로 분리                |
| 미등록 CN(CCD 파일 없음)               | `stranger` 정상 CA 인증서 검증 후 CCD 인증 실패·`AUTH_FAILED`로 거부                               |
| 가짜 CA 인증서(정상 tls-crypt 키 유지) | `sejin`에 대해 `unable to get local issuer certificate`·`unknown CA`·`TLS handshake failed`로 거부 |
| 로그 시각 자동 설정                    | 기존 수동 override를 제거한 뒤 스크립트 재실행으로 파일 생성·시각 표시 확인                        |

VM 패키지는 OpenVPN `2.7.0-1ubuntu1.4`, Easy-RSA `3.2.5-1`, CloudWatch Agent `1.300075.0b2061-1`이었다. 최초 실행은 EC2 메타데이터 접근에서 중단됐고, 로컬 전용 생략 옵션으로 재실행해 설치 완료를 확인했다. CloudWatch는 패키지 설치와 설정 파일 작성까지만 시험했다.

서버 로그 표기 시각은 정상 접속 `01:32:05~06`, 미등록 CN 거부 `01:42:40`, 가짜 CA 거부 `01:46:28`이다. Mac 캡처는 9시간 뒤의 시각으로 대조했다. 다른 네 명의 CCD 파일 내용은 확인했지만 실제 정상 접속은 `sejin`으로 시험했다. 라우팅 설정 확인을 AWS 내부망 도달 검증으로 해석하지 않는다.

VM에서 확인하지 못한 것은 EC2 환경에서만 알 수 있다. 예행에서 반드시 본다.

- Session Manager 접속과 Fleet Manager Online
- CloudWatch 에이전트 적용과 `/cnb/vpn` 로그 도착(KMS 권한 포함)
- 내부망 방향 통신과 NFW flow 기록
- EC2의 서비스 유닛과 OpenVPN 버전이 UTM과 같은지

## 부록 B. 예행 전 합의·확인할 것

- **CloudWatch 이벤트 시각 해석**: 서버 로그 시각은 스크립트에서 자동 설정하도록 반영했다. 다만 현재 에이전트 JSON에는 `timestamp_format`이 없어 CloudWatch 이벤트의 시각은 로그 본문의 발생 시각을 파싱한 값이 아니다. 에이전트 처리 시점과 실제 사건 발생 시점을 혼동하지 않고, Flow Logs 대조 시 메시지에 기록된 시각과 서버 시간대를 확인한다. CloudWatch 이벤트 시각도 본문 시각과 맞출 필요가 있으면 형식·시간대를 설정하고 예행에서 검증한다.
- **.ovpn 전달 수단**: 4번 참고. 팀에서 정한다.
- **CN·고정 IP**: 1번의 값은 제안값이다.
- **CloudWatch 에이전트 .deb 서명 검증**: 도입하지 않았다. 5.2 한계에 "HTTPS로 받되 서명 검증은 하지 않음"을 적는다.
