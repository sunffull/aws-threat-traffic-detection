---
name: web-app-install
description: WBS 4.0 웹서버를 골든 AMI로 띄워 DVWA와 CNB 가상은행 화면·합성 데이터를 얹고 확인하는 절차이며, 내부망 웹서버에 인터넷 경로를 여는 설치 모드는 골든 AMI를 쓸 수 없을 때의 대비책(2절)으로만 쓰고 AMI에 DB 비밀번호·합성 데이터·저장소 파일을 넣는 데는 쓰지 않는다.
---

# CNB 실습 웹앱 설치 (WBS 4.0)

## 대상과 실행 범위

웹서버(`internal-web-server`, Ubuntu 26.04)에 Apache·PHP·MariaDB·DVWA를 올리고 CNB 가상은행 화면과 합성 데이터를 얹는 절차입니다.
명령은 한 줄씩 복사해 실행합니다. 오류가 나면 그 줄부터 다시 합니다.

패키지와 DVWA는 내부망과 연결이 없는 빌드 환경(계정 기본 VPC)에서 골든 AMI로 미리 만들고(0절), 웹서버는 그 AMI로 띄웁니다. 그래서 내부망 웹서버에는 인터넷 경로를 열지 않습니다(전자금융감독규정 제15조①3호). AMI에는 공개 패키지와 공개 DVWA 코드만 넣고, DB 비밀번호·합성 데이터·저장소 파일은 넣지 않습니다.

| 시점 | 실행 절 |
|---|---|
| apply 전 1회 (승민 PC) | 0 |
| apply 후 웹서버 준비 (4.6 순서7~8) | 1 → 3 → 4 → 5 → 6 |
| AMI를 쓸 수 없을 때만 (대비책) | `install_mode = true`로 apply → 1 → 2 → 3 → 4 → 5 → 6 → `install_mode = false`로 apply |

## 사전 조건

| 파일 | 용도 |
|---|---|
| `dvwa-config.php` | DVWA 설정. 보안 수준 low, DB 비밀번호 자리 `__DB_PASSWORD__` |
| `health.html` | ALB 상태 검사 경로 `/health.html` (로그인 리디렉션 없이 200) |
| `branding/` | DVWA와 같은 상대경로의 교체 파일. 원본은 고치지 않고 덮어씀 |
| `cnb_seed.sql` | 합성 고객 데이터(S등급). `gen_seed.py`로 생성 |
| `build_web_ami.sh` | 골든 AMI 빌드 EC2의 user-data. 패키지·DVWA 설치와 정리 뒤 스스로 종료 |
| `build_golden_ami.sh` | 골든 AMI 빌드 실행 스크립트(승민 PC). 빌드 EC2 생성부터 AMI 생성·정리·tfvars 반영까지 한 번에 |

DVWA는 커밋 `a1978a2fed195acd093010af6395f86a281537ca`에 고정합니다. `branding/`의 PHP 파일은 이 커밋의 원본을 바탕으로 만들었으므로 다른 커밋을 쓰면 화면이 깨질 수 있습니다.

## 절차

### 0. 골든 AMI 빌드 (승민 PC Git Bash, apply 전 1회)

AMI(Amazon Machine Image)는 EC2를 띄울 때 쓰는 디스크 이미지이고, 골든 AMI는 필요한 패키지를 미리 설치해 둔 우리 전용 AMI입니다. `build_golden_ami.sh` 하나가 빌드 전체를 실행하고, 마지막에 AMI ID를 출력합니다. tfvars 경로를 함께 주면 그 파일의 `web_server_ami_id`도 바꿔 줍니다.

```bash
aws login
bash scripts/web/build_golden_ami.sh ~/cnb-demo.tfvars
```

tfvars를 바꾸지 않으려면 경로 없이 `bash scripts/web/build_golden_ami.sh`로 실행하고, 마지막 줄의 AMI ID를 직접 옮겨 적습니다. 전체 25~50분이 걸리며 요금은 빌드 1회 100원 안팎, AMI 스냅샷 보관 월 600원 안팎입니다.

스크립트가 하는 일은 아래와 같습니다. 단계마다 시각과 결과를 출력합니다.

| 단계 | 내용 |
|---|---|
| 사전 확인 | `build_web_ami.sh` 줄바꿈이 LF인지, AWS 세션, tfvars에 `web_server_ami_id` 줄이 있는지, 이전 빌드 SG가 남아 있지 않은지 |
| 조회 | 계정 기본 VPC, 2a 기본 서브넷, Ubuntu 26.04 `20261028` 공식 AMI |
| 빌드 SG | `cnb-web-ami-build`. 인바운드 없음, 아웃바운드 80·443만 |
| 빌드 EC2 | t3.medium, 키 페어·IAM 역할 없음, IMDSv2만, 루트 볼륨은 AWS 관리형 키(`alias/aws/ebs`)로 암호화, user-data는 `build_web_ami.sh` |
| EIP | 계정 가드레일(`cnb-guardrails`)이 시작할 때 공인 IP 자동 할당을 막으므로, 공인 IP 없이 시작한 뒤 EIP를 연결 |
| 대기 | 설치가 끝나면 EC2가 스스로 종료. 최대 40분 기다리고 콘솔 출력에서 `CNB_AMI_BUILD_OK` 확인 |
| EIP 해제 | 빌드 EC2의 인터넷 연결 종료 |
| AMI 생성 | `cnb-web-golden-<날짜>`. available·비공개·암호화를 확인 |
| tfvars 반영 | 경로를 준 경우 `web_server_ami_id = "ami-…"`로 바꿈 |
| 정리 | 성공·실패와 상관없이 EIP 해제, 빌드 EC2 삭제, 빌드 SG 삭제, 남은 리소스 확인 |

정상이면 마지막 두 줄이 아래처럼 나옵니다.

```
[hh:mm:ss] 빌드 리소스 정리 확인(남은 EC2·EIP·SG 없음)

GOLDEN_AMI=ami-…
```

AMI는 Terraform 밖에서 만들고 AWS 관리형 키로 암호화하므로 `terraform destroy`를 해도 남고, 다시 apply할 때 그대로 재사용합니다. 3.3 고객 관리형 키는 destroy 때 삭제 대기에 들어가므로 AMI에 쓰지 않습니다. `build_web_ami.sh`가 바뀌었을 때만 다시 빌드하고, 이전 AMI는 정리 절의 명령으로 지웁니다.

**실패했을 때** — 스크립트가 `[실패]` 줄과 빌드 EC2 콘솔 출력 마지막 40줄을 보여 주고 빌드 리소스를 정리한 뒤 멈춥니다.

| 메시지 | 조치 |
|---|---|
| 줄바꿈이 CRLF | 안내된 `sed` 명령으로 LF로 바꾼 뒤 다시 실행(커밋하지 않음) |
| AWS 세션이 없음 | `aws login` 후 다시 실행 |
| 이전 빌드 SG가 남아 있음 | `aws ec2 delete-security-group --group-id <ID>` 후 다시 실행 |
| 빌드 스크립트가 끝까지 실행되지 않음 | 콘솔 출력에서 실패한 줄 확인. `snap … hold`, `cloud-init clean --machine-id`처럼 26.04에서 옵션이 다르면 `build_web_ami.sh`에서 해당 줄을 고친 뒤 다시 실행 |
| `[주의] 빌드 리소스가 남아 있습니다` | 표시된 ID를 콘솔이나 CLI로 지움 |

### 1. 파일 전송 (승민 PC, 4.6 순서6 이후)

관리 대역 VPN에 연결한 상태에서 실행합니다. 개인키 `~/.ssh/cnb-web-server`는 승민 PC에만 있습니다.

```bash
WEB_IP=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=internal-web-server" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].PrivateIpAddress" --output text)
```
```bash
scp -i ~/.ssh/cnb-web-server -r scripts/web ubuntu@$WEB_IP:/tmp/cnb-web
```
```bash
ssh -i ~/.ssh/cnb-web-server ubuntu@$WEB_IP
```

### 2. 설치 (대비책: 골든 AMI를 쓸 수 없을 때만, 설치 모드)

골든 AMI로 띄운 웹서버는 이 절을 건너뜁니다. AMI를 쓸 수 없을 때만 `web_server_ami_id`를 비우고 `install_mode = true`로 apply한 뒤 실행하고, 6절까지 마치면 `install_mode = false`로 apply해 인터넷 경로를 회수합니다.

```bash
sudo apt-get update
sudo apt-get install -y apache2 php php-mysqli php-gd mariadb-server git
sudo service mariadb start
sudo service apache2 start
sudo git clone https://github.com/digininja/DVWA.git /var/www/html/DVWA
sudo git -C /var/www/html/DVWA checkout a1978a2fed195acd093010af6395f86a281537ca
```

### 3. DVWA 설정과 DB 계정

DB 비밀번호는 서버에서 만들고 설정 파일에만 넣습니다. 저장소에는 남지 않습니다. 사람은 `sudo mysql`로 접속하므로 비밀번호를 알 필요가 없습니다.

```bash
sudo cp /tmp/cnb-web/dvwa-config.php /var/www/html/DVWA/config/config.inc.php
DB_PASSWORD=$(openssl rand -hex 16)
sudo mysql -e "CREATE USER 'dvwa'@'localhost' IDENTIFIED BY '$DB_PASSWORD'; GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'localhost';"
sudo sed -i "s/__DB_PASSWORD__/$DB_PASSWORD/" /var/www/html/DVWA/config/config.inc.php
unset DB_PASSWORD
sudo chown -R www-data:www-data /var/www/html/DVWA/hackable/uploads /var/www/html/DVWA/config
```

### 4. CNB 화면, 상태 검사 페이지, HTTPS

자체 서명 인증서(snakeoil)는 웹서버마다 새로 만듭니다. 골든 AMI에 들어 있는 빌드 EC2의 인증서와 개인키를 쓰지 않기 위해서입니다. `a2enmod`·`a2ensite`는 AMI에서 이미 켜져 있어도 다시 실행해도 됩니다.

```bash
sudo make-ssl-cert generate-default-snakeoil --force-overwrite
sudo cp -r /tmp/cnb-web/branding/* /var/www/html/DVWA/
sudo cp /tmp/cnb-web/health.html /var/www/html/health.html
sudo a2enmod ssl
sudo a2ensite default-ssl
sudo service apache2 reload
```

골든 AMI로 띄운 웹서버에서는 아래도 확인합니다.

```bash
systemctl is-active apache2 mariadb
systemctl is-enabled apt-daily.timer apt-daily-upgrade.timer
sudo git -C /var/www/html/DVWA rev-parse HEAD
```

`active` 두 줄, `disabled` 두 줄, 커밋 `a1978a2f…`가 나와야 합니다.

### 5. DB 생성(Create / Reset Database)과 합성 데이터 시딩

setup.php의 Create / Reset Database와 같은 동작을 curl로 실행하고, users 행 수가 `5`(DVWA 기본 계정)인지 본 뒤 시딩합니다.

```bash
cd /tmp && rm -f dvwa_cookie
SETUP_TOKEN=$(curl -s -c dvwa_cookie http://localhost/DVWA/setup.php | grep -o "user_token' value='[0-9a-f]*" | grep -o "[0-9a-f]\{32\}")
curl -s -o /dev/null -b dvwa_cookie -d "create_db=Create+%2F+Reset+Database&user_token=$SETUP_TOKEN" http://localhost/DVWA/setup.php
sudo mysql dvwa -e "SELECT COUNT(*) FROM users"
sudo mysql dvwa < /tmp/cnb-web/cnb_seed.sql
```

> **주의**: Create / Reset Database는 users 테이블을 지우고 다시 만듭니다. 시연 중 누군가 setup.php에서 이 버튼을 누르면 추가 컬럼과 합성 데이터가 사라집니다. 그때는 5장의 다섯 줄을 다시 실행합니다.

### 6. 확인

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost/health.html
curl -sk -o /dev/null -w "%{http_code}\n" https://localhost/health.html
sudo mysql --default-character-set=utf8mb4 dvwa -e "SELECT user_id, first_name, last_name, acct_no, rrn_masked FROM users WHERE user_id >= 101 LIMIT 3"
```

- 두 curl 모두 `200`
- 조회 결과에 CNB 고객 행(101번부터)이 나옴
- VPN 접속 PC 브라우저에서 `https://<ALB DNS>/DVWA/` 로그인(admin / password) 후 화면 좌측 하단 Security Level이 `low`

ALB DNS는 승민 PC에서 `terraform output -raw web_server_alb_dns_name`으로 확인합니다.

### 7. Before 화면 확보 (4.1·4.2 Before 자료)

Web ACL을 ALB에서 뗀 상태(`enable_web_acl_association = false`)에서 로그인 후 아래 주소를 열고 화면을 저장합니다.

1. 정상 조회: `/DVWA/vulnerabilities/sqli/?id=101&Submit=Submit`
2. 계좌·주민번호 자리 노출(시나리오6): `/DVWA/vulnerabilities/sqli/?id=1' UNION SELECT acct_no, rrn_masked FROM users-- -&Submit=Submit`
3. 반사형 XSS: `/DVWA/vulnerabilities/xss_r/?name=<script>alert(1)</script>`

Web ACL을 붙인 뒤 같은 주소가 403이 되는 화면이 After 자료입니다(4.2).

### 8. 합성 데이터 다시 만들기 (승민 PC)

```bash
python -m pip install -r scripts/web/requirements.txt
python scripts/web/gen_seed.py
python -m unittest discover -s scripts/web/tests
```

## 확인

확인 명령은 실행 순서를 지키기 위해 각 절 안에 있습니다.

| 확인 대상 | 위치 |
| --- | --- |
| 골든 AMI 빌드 결과와 빌드 리소스 정리 | 0절 |
| 골든 AMI로 띄운 웹서버의 서비스·`apt-daily` 타이머·DVWA 커밋 | 4절 |
| DB 생성 뒤 users 행 수 | 5절 |
| 상태 검사, CNB 고객 행, DVWA 보안 수준 | 6절 |

## 정리

AMI와 스냅샷은 5.3 정리 때 지웁니다.

```bash
aws ec2 deregister-image --image-id "<GOLDEN_AMI>"
aws ec2 delete-snapshot --snapshot-id "$(aws ec2 describe-snapshots --owner-ids self --filters Name=tag:Name,Values=cnb-web-golden --query "Snapshots[0].SnapshotId" --output text)"
```
