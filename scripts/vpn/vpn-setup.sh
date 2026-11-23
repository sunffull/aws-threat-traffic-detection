#!/usr/bin/env bash
# WBS 4.4: Ubuntu VPN 서버 설치 초안. 저장소에는 비밀값 없는 틀만 보관한다.
# 승민: 저장소 밖 사본에 아래 인증서 4개와 실제 클라이언트 CN을 입력한다.
# Session Manager에서 sudo -i, unset HISTFILE 후 파일로 저장하고 bash로 실행한다.
# CA 개인 키와 클라이언트 개인 키는 이 파일에도 서버에도 넣지 않는다.

# -----------------------------------------------------------------------------
# 1. 실행 옵션과 입력값 준비 (인증서·키, 사람별 고정 IP, 파일 경로)
# -----------------------------------------------------------------------------
set -euo pipefail
set +x
umask 077

CA_CERT=$(cat <<'CA_CERT_EOF'
__CA_CERT__
CA_CERT_EOF
)
SERVER_CERT=$(cat <<'SERVER_CERT_EOF'
__SERVER_CERT__
SERVER_CERT_EOF
)
SERVER_KEY=$(cat <<'SERVER_KEY_EOF'
__SERVER_KEY__
SERVER_KEY_EOF
)
TLS_CRYPT_KEY=$(cat <<'TLS_CRYPT_KEY_EOF'
__TLS_CRYPT_KEY__
TLS_CRYPT_KEY_EOF
)

# TODO: 사람별 CN, 고정 IP 확정 (아래 값은 제안값)
# - CLIENT_CNS: 승민이 발급한 인증서의 Common Name과 일치하도록 수정
# - CLIENT_IPS: 승민, 해찬: 관리 대역(10.8.0.x) / 세진, 도훈, 민우: 공격 대역(10.8.1.x)에서 개별 IP 확정
CLIENT_CNS=(seungmin haechan sejin dohun minwoo)
CLIENT_IPS=(10.8.0.10 10.8.0.11 10.8.1.10 10.8.1.11 10.8.1.12)

VPN_DIR=/etc/openvpn/server
LOG_DIR=/var/log/openvpn
CW_CONFIG=/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
WORK_DIR=''
RESTART_UNITS=()

# -----------------------------------------------------------------------------
# 2. 오류 처리와 종료 시 정리 준비 (임시 파일 삭제·자동 업데이트 복구)
# -----------------------------------------------------------------------------
die() { printf '오류: %s\n' "$*" >&2; exit 1; }
cleanup() {
    local result=$?
    trap - EXIT
    if [[ -n "$WORK_DIR" ]]; then rm -rf -- "$WORK_DIR"; fi
    # 설치 전 실행 중이었던 자동 업데이트 서비스·타이머만 복구한다.
    local unit
    if [[ -n ${RESTART_UNITS[*]:-} ]]; then
        for unit in "${RESTART_UNITS[@]}"; do
            systemctl start "$unit" || printf '복구 확인 필요: %s\n' "$unit" >&2
        done
    fi
    exit "$result"
}
trap cleanup EXIT
trap 'printf "설치 실패: 스크립트 %s행. 오류 해결 후 다시 실행하세요.\n" "$LINENO" >&2' ERR

# -----------------------------------------------------------------------------
# 3. 실행 전 검사 (인증서 입력 여부·실행 환경·CN 및 IP 배정)
# -----------------------------------------------------------------------------
# 비어 있는 틀은 패키지 설치나 시스템 파일 변경 전에 중단한다.
for name in CA_CERT SERVER_CERT SERVER_KEY TLS_CRYPT_KEY; do
    value=${!name}
    [[ -n "$value" && "$value" != *'__'* ]] || die "$name 자리를 채워야 합니다."
    [[ "$value" != *$'\r'* ]] || die "$name 값은 LF로 저장해야 합니다."
done
unset value
[[ $EUID -eq 0 ]] || die 'sudo -i로 root bash에 들어간 뒤 실행하세요.'
[[ -f /etc/os-release ]] || die 'Ubuntu 서버에서 실행하세요.'
# shellcheck source=/dev/null
source /etc/os-release
[[ "$ID" == ubuntu ]] || die 'Ubuntu 전용 스크립트입니다.'
[[ $(dpkg --print-architecture) == amd64 ]] || die '현재 초안은 amd64 전용입니다.'
[[ -f /etc/apt/sources.list.d/ubuntu.sources ]] || die 'ubuntu.sources 파일이 없습니다.'
[[ ${#CLIENT_CNS[@]} -eq 5 && ${#CLIENT_IPS[@]} -eq 5 ]] || die '5명의 CN과 IP를 확인하세요.'
for i in "${!CLIENT_CNS[@]}"; do
    cn=${CLIENT_CNS[$i]}
    ip=${CLIENT_IPS[$i]}
    [[ "$cn" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die 'CN은 영문·숫자·밑줄·하이픈으로 지정하세요.'
    if (( i < 2 )); then prefix=10.8.0.; else prefix=10.8.1.; fi
    [[ "$ip" == "$prefix"* ]] || die "$cn 대역 배정을 확인하세요."
    octet=${ip##*.}
    [[ "$ip" == "$prefix$octet" ]] || die "$cn IP 형식이 잘못됐습니다."
    [[ "$octet" =~ ^[1-9][0-9]{0,2}$ ]] || die "$cn IP 형식이 잘못됐습니다."
    (( octet >= 2 && octet <= 254 )) || die "$cn IP 끝자리는 2~254여야 합니다."
    for ((j=0; j<i; j++)); do
        [[ "$cn" != "${CLIENT_CNS[$j]}" && "$ip" != "${CLIENT_IPS[$j]}" ]] || die 'CN 또는 IP가 중복됩니다.'
    done
done

# -----------------------------------------------------------------------------
# 4. 패키지 설치 준비 및 설치 (자동 업데이트 중지·HTTPS apt·잠금 대기)
# -----------------------------------------------------------------------------
# 부팅 직후 apt 잠금 충돌을 줄인다. 타이머도 설치 중 재시작하지 못하게 멈춘다.
for unit in apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service unattended-upgrades.service; do
    if [[ $(systemctl show "$unit" -p LoadState --value) != not-found ]]; then
        if systemctl is-active --quiet "$unit"; then RESTART_UNITS+=("$unit"); fi
        systemctl stop "$unit"
    fi
done

# DMZ Public NACL의 상시 허용 포트인 HTTPS로 패키지를 받는다.
sed -i 's#http://#https://#g' /etc/apt/sources.list.d/ubuntu.sources
export DEBIAN_FRONTEND=noninteractive
apt-get -o DPkg::Lock::Timeout=300 update
apt-get -o DPkg::Lock::Timeout=300 install -y openvpn easy-rsa curl ca-certificates openssl

# -----------------------------------------------------------------------------
# 5. 서버 인증서·키 검증 및 배치
# -----------------------------------------------------------------------------
WORK_DIR=$(mktemp -d /root/cnb-vpn-setup.XXXXXX)
printf '%s\n' "$CA_CERT" > "$WORK_DIR/ca.crt"
printf '%s\n' "$SERVER_CERT" > "$WORK_DIR/server.crt"
printf '%s\n' "$SERVER_KEY" > "$WORK_DIR/server.key"
printf '%s\n' "$TLS_CRYPT_KEY" > "$WORK_DIR/tls-crypt.key"
unset CA_CERT SERVER_CERT SERVER_KEY TLS_CRYPT_KEY

# CA 서명·서버 용도·유효기간과 인증서에 대응하는 개인 키를 확인한다.
openssl verify -purpose sslserver -CAfile "$WORK_DIR/ca.crt" "$WORK_DIR/server.crt"
openssl x509 -in "$WORK_DIR/server.crt" -checkend 0 -noout
openssl x509 -in "$WORK_DIR/server.crt" -pubkey -noout > "$WORK_DIR/cert.pub"
openssl pkey -in "$WORK_DIR/server.key" -passin pass: -pubout > "$WORK_DIR/key.pub"
cmp -s "$WORK_DIR/cert.pub" "$WORK_DIR/key.pub" || die '서버 인증서와 개인 키가 일치하지 않습니다.'

install -d -m 700 "$VPN_DIR" "$VPN_DIR/ccd" "$LOG_DIR"
for file in ca.crt server.crt server.key tls-crypt.key; do
    install -m 600 "$WORK_DIR/$file" "$VPN_DIR/$file"
done

# -----------------------------------------------------------------------------
# 6. OpenVPN 설정 작성 (사람별 고정 IP·split tunnel·tls-crypt·로그)
# -----------------------------------------------------------------------------
# 이 디렉터리는 스크립트 전용이다. 재실행 시 이전 구성원의 CCD 파일도 제거한다.
find "$VPN_DIR/ccd" -maxdepth 1 -type f -delete
for i in "${!CLIENT_CNS[@]}"; do
    printf 'ifconfig-push %s 255.255.0.0\n' "${CLIENT_IPS[$i]}" > "$VPN_DIR/ccd/${CLIENT_CNS[$i]}"
done

cat > "$VPN_DIR/server.conf" <<'OPENVPN_EOF'
port 1194
proto udp
dev tun
topology subnet
# 모두 CCD로 고정 IP를 배정하여 동적 풀과 충돌하지 않게 한다.
server 10.8.0.0 255.255.0.0 nopool
client-config-dir /etc/openvpn/server/ccd
ccd-exclusive
push "route 10.1.0.0 255.255.0.0"
ca /etc/openvpn/server/ca.crt
cert /etc/openvpn/server/server.crt
key /etc/openvpn/server/server.key
tls-crypt /etc/openvpn/server/tls-crypt.key
dh none
tls-version-min 1.2
verify-client-cert require
remote-cert-tls client
data-ciphers AES-256-GCM:AES-128-GCM
keepalive 10 120
persist-key
persist-tun
status /var/log/openvpn/status.log 10
status-version 3
log-append /var/log/openvpn/server.log
verb 3
OPENVPN_EOF

# -----------------------------------------------------------------------------
# 7. IP 포워딩·로그 시각 설정 및 OpenVPN 서비스 시작
# -----------------------------------------------------------------------------
# NAT·MASQUERADE는 설정하지 않는다. 사용자 10.8.x.x를 TGW·검사 VPC까지 보존한다.
printf 'net.ipv4.ip_forward = 1\n' > /etc/sysctl.d/99-cnb-vpn.conf
sysctl -p /etc/sysctl.d/99-cnb-vpn.conf

# Ubuntu 패키지의 시각 생략 옵션을 제거한다. 이 인스턴스의 override는 스크립트가 관리한다.
# 패키지 원본 유닛은 유지하고, VM에서 검증한 실행 명령을 매번 같은 내용으로 작성한다.
install -d -m 755 /etc/systemd/system/openvpn-server@server.service.d
cat > /etc/systemd/system/openvpn-server@server.service.d/override.conf <<'SYSTEMD_EOF'
[Service]
ExecStart=
ExecStart=/usr/sbin/openvpn --status %t/openvpn-server/status-%i.log --status-version 2 --config %i.conf
SYSTEMD_EOF
systemctl daemon-reload
# 조회 실패를 정상 적용으로 오인하지 않고, 다른 drop-in의 시각 생략 옵션도 확인한다.
if ! effective_exec_start=$(systemctl show openvpn-server@server -p ExecStart --value); then
    die 'OpenVPN의 적용된 ExecStart를 조회하지 못했습니다. 유닛을 확인하세요.'
fi
[[ -n "$effective_exec_start" ]] || die 'OpenVPN의 적용된 ExecStart가 비어 있습니다. 유닛을 확인하세요.'
if [[ "$effective_exec_start" == *--suppress-timestamps* ]]; then
    die 'override 적용 후에도 --suppress-timestamps가 남아 있습니다. 유닛을 확인하세요.'
fi
systemctl enable openvpn-server@server
systemctl restart openvpn-server@server
systemctl is-active --quiet openvpn-server@server

# -----------------------------------------------------------------------------
# 8. CloudWatch Agent 설치 (HTTPS .deb·기존 설치 재사용)
# -----------------------------------------------------------------------------
# CloudWatch Agent는 HTTPS로 받는다. 이미 설치되어 있으면 재사용한다.
if ! dpkg-query -W -f='${Status}' amazon-cloudwatch-agent 2>/dev/null | grep -qx 'install ok installed'; then
    curl --fail --show-error --silent --location --proto '=https' --proto-redir '=https' \
        --retry 3 --connect-timeout 15 --max-time 300 \
        https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb \
        -o "$WORK_DIR/amazon-cloudwatch-agent.deb"
    apt-get -o DPkg::Lock::Timeout=300 install -y "$WORK_DIR/amazon-cloudwatch-agent.deb"
fi

# -----------------------------------------------------------------------------
# 9. OpenVPN 로그 수집 설정 및 CloudWatch Agent 시작 (/cnb/vpn)
# -----------------------------------------------------------------------------
cat > "$CW_CONFIG" <<'CLOUDWATCH_EOF'
{
  "agent": {"region": "ap-northeast-2", "run_as_user": "root"},
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [{
          "file_path": "/var/log/openvpn/server.log",
          "log_group_name": "/cnb/vpn",
          "log_stream_name": "{instance_id}/openvpn"
        }]
      }
    }
  }
}
CLOUDWATCH_EOF
# 로컬 VM에는 EC2 메타데이터가 없으므로 명시한 경우에만 적용·시작을 생략한다.
if [[ "${VPN_SETUP_SKIP_CLOUDWATCH_START:-0}" == 1 ]]; then
    printf '경고: CloudWatch 설정 적용·시작을 건너뜁니다(로컬 VM 시험 전용).\n' >&2
    printf '%s\n' '로컬 설치 완료. VPN 접속·고정 IP·로컬 로그는 별도로 확인하세요. CloudWatch 전송은 미검증입니다.'
else
    /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
        -a fetch-config -m ec2 -s -c "file:$CW_CONFIG"
    systemctl enable amazon-cloudwatch-agent
    systemctl is-active --quiet amazon-cloudwatch-agent
    printf '%s\n' '설치 완료. VPN 접속·고정 IP·내부망 경로·/cnb/vpn 실제 로그 도착은 별도로 확인하세요.'
fi
