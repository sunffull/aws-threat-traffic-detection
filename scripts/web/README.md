---
name: web-app-install
description: WBS 4.0에서 골든 AMI로 웹서버를 시작하고 DVWA에 CNB 가상은행 화면과 합성 데이터를 적용한 뒤 동작을 확인하는 절차입니다. 내부망 웹서버에 인터넷 경로를 여는 설치 모드(2절)는 골든 AMI를 사용할 수 없을 때만 사용합니다. AMI에는 DB 비밀번호·합성 데이터·저장소 파일을 넣지 않습니다.
---

# CNB 실습 웹앱 설치 (WBS 4.0)

이 문서는 웹서버에 Apache·PHP·MariaDB·DVWA를 설치하고 CNB 가상은행 화면과 합성 고객 데이터를 적용하는 절차를 안내합니다. 설치 후 HTTPS 접속과 고객 데이터 조회가 정상적으로 동작하는지 확인하는 방법도 다룹니다.

## 대상과 실행 범위

작업 대상은 Ubuntu 26.04를 사용하는 내부망 웹서버(`internal-web-server`)입니다. 명령은 한 줄씩 복사해 실행합니다. 오류가 나면 해당 줄부터 다시 실행합니다.

패키지와 DVWA는 내부망과 연결이 없는 빌드 환경(계정 기본 VPC)에서 [4단계](../../docs/step4_web-golden-ami.md)의 골든 AMI에 미리 설치하고, 웹서버는 그 AMI로 띄웁니다. 그래서 내부망 웹서버에는 인터넷 경로를 열지 않습니다(전자금융감독규정 제15조①3호). AMI에는 공개 패키지와 공개 DVWA 코드만 넣고, DB 비밀번호·합성 데이터·저장소 파일은 넣지 않습니다.

| 시점 | 실행 절 |
|---|---|
| apply 전 1회 (승민 PC) | [4단계. 골든 AMI 준비](../../docs/step4_web-golden-ami.md) |
| apply 후 웹서버 준비 (4.6 순서7~8) | 1 → 3 → 4 → 5 → 6 |
| AMI를 쓸 수 없을 때만 (대비책) | `install_mode = true`로 apply → 1 → 2 → 3 → 4 → 5 → 6 → `install_mode = false`로 apply |

## 사전 조건

| 파일 | 용도 |
|---|---|
| `dvwa-config.php` | DVWA 설정 파일입니다. 보안 수준은 low이며, `__DB_PASSWORD__` 자리에 DB 비밀번호를 넣습니다. |
| `health.html` | ALB가 상태를 검사하는 `/health.html` 경로에서 로그인 리디렉션 없이 200을 반환합니다. |
| `branding/` | DVWA 원본을 직접 편집하지 않고 같은 상대 경로에 있는 파일을 이 폴더의 파일로 덮어씁니다. |
| `cnb_seed.sql` | `gen_seed.py`로 생성한 합성 고객 데이터(S등급)를 담고 있습니다. |
| `build_web_ami.sh` | 골든 AMI 빌드용 EC2에서 user-data로 실행됩니다. 패키지와 DVWA 설치 및 정리를 마치면 인스턴스가 자동으로 종료됩니다. |
| `build_golden_ami.sh` | 승민 PC에서 빌드용 EC2와 AMI를 생성하고 빌드 리소스를 정리합니다. tfvars 경로를 지정하면 AMI ID도 반영합니다. |

DVWA는 [커밋 `a1978a2fed195acd093010af6395f86a281537ca`](https://github.com/digininja/DVWA/tree/a1978a2fed195acd093010af6395f86a281537ca)에 고정합니다. `branding/`의 PHP 파일은 이 커밋의 원본을 바탕으로 만들었으므로 다른 커밋을 쓰면 화면이 깨질 수 있습니다.

## 라이선스와 변경 내역

2026년 11월 17일 CNB 팀은 DVWA의 DB 설정과 기본 보안 수준을 실습 환경에 맞추고, 로그인·홈 화면과 공통 메뉴, 스타일, 로고를 변경했습니다.

- `dvwa-config.php`와 `branding/`에는 DVWA의 기존 라이선스인 [GNU GPL v3 이상](COPYING.txt)이 적용됩니다.
- CNB 팀이 독립적으로 작성한 AMI 빌드 스크립트, 합성 데이터 생성기와 테스트, 시드 SQL, 상태 검사 페이지에는 [MIT 라이선스](../../LICENSE)가 적용됩니다.

원본 파일과 수정본의 대응 관계는 [외부 소프트웨어 고지](../../THIRD_PARTY_NOTICES.md)에 정리했습니다.

## 절차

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

- 두 curl 명령의 응답 코드가 모두 `200`인지 확인합니다.
- 조회 결과에 101번부터 시작하는 CNB 고객 데이터가 표시되는지 확인합니다.
- VPN에 연결한 PC의 브라우저에서 `https://<ALB DNS>/DVWA/`에 로그인(admin / password)한 뒤 화면 왼쪽 아래의 Security Level이 `low`인지 확인합니다.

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
| 골든 AMI 빌드 결과와 빌드 리소스 정리 | [4단계 확인](../../docs/step4_web-golden-ami.md#확인) |
| 골든 AMI로 띄운 웹서버의 서비스·`apt-daily` 타이머·DVWA 커밋 | 4절 |
| DB 생성 뒤 users 행 수 | 5절 |
| 상태 검사, CNB 고객 행, DVWA 보안 수준 | 6절 |

## 정리

AMI와 스냅샷은 5.3 정리 때 지웁니다.

```bash
aws ec2 deregister-image --image-id "<GOLDEN_AMI>"
aws ec2 delete-snapshot --snapshot-id "$(aws ec2 describe-snapshots --owner-ids self --filters Name=tag:Name,Values=cnb-web-golden --query "Snapshots[0].SnapshotId" --output text)"
```
