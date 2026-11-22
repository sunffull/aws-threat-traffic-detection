# VPN 서버 설치 초안 (WBS 4.4)

`vpn-setup.sh`는 Ubuntu 26.04 amd64 VPN 서버용 틀입니다. 저장소 사본에는 인증서·키를 넣지 않습니다. 현재 실제 VM·AWS 동작 검증 전입니다.

## 담당과 준비

- 세진: 비밀값 없는 틀 작성, 로컬 VM 시험, Session Manager·KMS Terraform 권한 연결 및 절차 정리.
- 승민: 저장소 밖 사본에 `__CA_CERT__`, `__SERVER_CERT__`, `__SERVER_KEY__`, `__TLS_CRYPT_KEY__`를 각각 전체 파일 내용으로 교체. 완성본은 승민 PC에만 LF로 보관합니다. CA 개인 키는 넣지 않습니다.
- `CLIENT_CNS`는 발급한 클라이언트 인증서의 CN과 일치시킵니다. 현재 CN과 개별 IP는 제안값입니다. 승민·해찬은 `10.8.0.x`, 세진·도훈·민우는 `10.8.1.x`로 확정합니다.

빈 인증서 자리가 있으면 시스템 변경 전에 중단합니다. 입력한 서버 키는 암호가 없는 서비스용 키여야 합니다. 서버에서 PKI를 생성하거나 `.ovpn`을 발급하지 않습니다.

## 실행 전제

- VPN 역할에 `AmazonSSMManagedInstanceCore`, `CloudWatchAgentServerPolicy`와 WBS의 KMS 권한이 연결되어 있어야 합니다. 이 스크립트는 IAM을 변경하지 않습니다.
- Terraform에서 암호화된 `/cnb/vpn` 로그 그룹이 생성되어 있어야 합니다.
- VPN 서버의 EIP·IGW 경로·HTTPS 송신과 TGW·검사 VPC·내부망의 VPN 반환 경로가 구성되어 있어야 합니다. EC2 source/destination check는 꺼져 있어야 합니다.
- Session Manager 세션 로깅은 사용하지 않습니다. 완성본을 붙여 넣으면 서버 키가 로그에 포함되기 때문입니다.

## 실행 (승민, Session Manager)

Fleet Manager에서 VPN 서버가 Online인지 확인한 뒤 접속합니다.

```bash
sudo -i
unset HISTFILE
```

저장소 밖 완성본 전체를 아래 방식으로 저장합니다. `VPN_SETUP_UPLOAD_EOF`는 스크립트 내부 구분자와 다른 이름입니다.

```bash
cat > /root/vpn-setup.sh <<'VPN_SETUP_UPLOAD_EOF'
# 이 줄 대신 완성본 전체를 붙여 넣습니다.
VPN_SETUP_UPLOAD_EOF
chmod 600 /root/vpn-setup.sh
bash /root/vpn-setup.sh
```

실행 후 아래 확인 절차를 진행하고, [설치 버전 기록과 서버의 설치 사본 삭제](#설치-버전-기록과-서버의-설치-사본-삭제)의 기준에 따라 `/root/vpn-setup.sh`를 삭제합니다. 가짜 CA 시험이나 전체 시연 종료까지 사본을 보관할 필요는 없습니다.

스크립트는 자동 업데이트를 잠시 멈추고, HTTPS apt 소스와 300초 잠금 대기를 사용합니다. 종료 시 원래 실행 중이던 서비스·타이머를 복구합니다. 이는 apt 잠금 충돌만 피하고 설치 실패 뒤에도 운영체제 자동 업데이트가 계속 꺼져 있지 않게 하려는 의도입니다. 시연 중 업데이트를 차단할 운영 정책은 별도로 확정해야 합니다. 설정 파일은 같은 경로에 덮어쓰고 서비스를 재시작하므로 재실행 시 기존 VPN 연결이 끊길 수 있습니다. `/etc/openvpn/server/ccd`는 스크립트가 전담하며 이전 일반 파일을 제거한 뒤 현재 5명으로 다시 만듭니다.

예행에서 HTTPS apt가 실패하면 원인을 기록합니다. WBS의 시연일 대안은 `install_mode = true`로 apply → 순서 2-b → `false`로 apply 후 순서 3 진행입니다. 스크립트가 Terraform을 실행하거나 NACL을 변경하지는 않습니다.

## 확인

```bash
systemctl status openvpn-server@server --no-pager
systemctl status amazon-cloudwatch-agent --no-pager
sysctl net.ipv4.ip_forward
```

사람별 VPN 접속 IP와 split tunnel 경로를 확인하고, CloudWatch `/cnb/vpn`에 인증·접속 로그가 실제로 도착하는지 봅니다. 에이전트가 active여도 로그 전송 성공을 보장하지는 않습니다. 이 스크립트는 NAT를 추가하지 않으므로, 시험 VM에 기존 MASQUERADE가 있다면 별도로 확인해야 합니다.

### 접속 로그 증빙 (로컬 VM·예행)

정상 인증서로 접속한 뒤 다음을 확인합니다. 각 시험의 실행 시각과 시간대를 함께 기록합니다.

```bash
systemctl cat openvpn-server@server
tail -n 100 /var/log/openvpn/server.log
cat /var/log/openvpn/status.log
```

`server.log`에서 인증서 CN, 할당된 `10.8.x.x`, 접속 시각을 확인하고 `/cnb/vpn`에도 같은 내용이 도착하는지 봅니다. 상태 파일에는 CN·실제 접속 주소·가상 IP가 나오지만, 현재 에이전트는 `server.log`만 수집합니다. 상태 파일만 보고 CloudWatch 증빙이 준비됐다고 판정하지 않습니다.

서비스 유닛에 `--suppress-timestamps`가 있으면 파일 로그의 시각도 실제 출력으로 확인합니다. 누락됐다면 해당 옵션을 제거하는 systemd override를 검토하고 재시험합니다. 로그 상세도인 `verb`를 올리는 것으로 시각 생략이 해결되지는 않습니다. 현재 `verb 3`은 유지하고, CN·할당 IP가 실제로 누락될 때만 로그 상세도나 수집 대상을 조정합니다.

### 가짜 CA 인증서 거부 시험

승민이 시험용 클라이언트 프로필을 준비합니다. 정상 프로필의 서버 주소, 서버 신뢰용 `ca`(정상 CA), 서버 용도 검증 설정과 **정상 `tls-crypt` 키는 유지**하고, 클라이언트 `cert`와 `key`만 가짜 CA로 발급한 서로 대응하는 시험용 인증서·키로 교체합니다. 가짜 CA 개인 키는 서버에 넣지 않습니다.

이 프로필로 접속을 시도해 서버의 클라이언트 인증서 검증에서 거부되는지 확인합니다. 클라이언트 실패 화면, `/cnb/vpn`의 인증서 검증 실패 기록, 해당 시각·출발지의 Flow Logs UDP 1194 ACCEPT를 함께 확보합니다. 정상 `tls-crypt` 키가 없으면 인증서 검증까지 도달하지 못합니다. 이때 복호화 오류 등이 기록될 수는 있어도 가짜 CA 인증서 거부 증빙을 대신하지는 못합니다. 서버 신뢰용 CA까지 가짜 CA로 바꾸면 클라이언트가 서버를 먼저 거부할 수 있으므로 구분합니다.

### 설치 버전 기록과 서버의 설치 사본 삭제

예행과 시연일 각각 다음 결과를 5.2 소프트웨어·버전 표용으로 기록합니다. `latest` 다운로드와 기존 설치 재사용 때문에 두 날짜의 버전이 같다고 가정하지 않습니다.

```bash
date -Is
cat /etc/os-release
openvpn --version | head -n 1
dpkg-query -W -f='${Package}\t${Version}\n' openvpn easy-rsa amazon-cloudwatch-agent
```

현재 스크립트는 HTTPS로 `.deb`를 받지만 별도 GPG 서명 검증은 하지 않습니다. AWS는 `.sig`와 공개 키를 제공하므로 검증 추가가 가능합니다. 버전 기록은 서명 검증을 대신하지 않습니다.

설치 명령이 성공하고, `openvpn-server@server`와 `amazon-cloudwatch-agent`가 모두 active이며, 정상 인증서로 VPN 접속 1건이 성공하면 서버에 올린 완성본 사본을 삭제합니다. CloudWatch 로그 도착 확인과 가짜 CA 시험은 사본 삭제 후에도 진행할 수 있습니다. 실패한 설치를 중단할 때도 오류 확인 후 같은 사본을 정리합니다. 재실행에 필요한 원본은 승민 PC의 저장소 밖에 유지합니다.

```bash
rm -f -- /root/vpn-setup.sh
```

이는 키가 중복 포함된 설치 사본을 줄이는 조치이며 저장장치의 완전 삭제를 보장하지 않습니다. `shred`도 파일 시스템·저장 방식에 따라 완전 삭제를 보장하지 않으므로 필수 단계로 넣지 않습니다. 서비스에 필요한 `/etc/openvpn/server/server.key`와 `tls-crypt.key`는 삭제하지 않습니다.

내부 ALB 연결은 앱 설치 뒤 HTTPS 응답과 NFW flow로 확인합니다. 앱 설치 전에는 502·503이 나올 수 있고, ping은 통행 룰에 없어 실패할 수 있습니다. 위 절차의 로컬 VM·AWS 실행 결과는 아직 검증되지 않았습니다.

## 참고

- [OpenVPN 2.6 매뉴얼](https://openvpn.net/community-docs/community-articles/openvpn-2-6-manual/): subnet·CCD·고정 IP 설정
- [CloudWatch Agent 설정](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/CloudWatch-Agent-Configuration-File-Details.html): 파일 로그 수집 설정
- [OpenVPN 서비스 유닛 원본](https://github.com/OpenVPN/openvpn/blob/master/distro/systemd/openvpn-server%40.service.in): upstream의 `--suppress-timestamps` 사용 예. Ubuntu 설치 유닛은 VM에서 확인
- [CloudWatch Agent 패키지 서명 검증](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/verify-CloudWatch-Agent-Package-Signature.html)
- [GNU shred의 제약](https://www.gnu.org/software/coreutils/manual/html_node/shred-invocation.html)
