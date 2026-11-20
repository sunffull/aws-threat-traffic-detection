# CNB 실습 웹앱 설치 (WBS 4.0)

웹서버(`internal-web-server`, Ubuntu 26.04)에 Apache·PHP·MariaDB·DVWA를 올리고 CNB 가상은행 화면과 합성 데이터를 얹는 절차입니다.
명령은 한 줄씩 복사해 실행합니다. 오류가 나면 그 줄부터 다시 합니다.

| 파일 | 용도 |
|---|---|
| `dvwa-config.php` | DVWA 설정. 보안 수준 low, DB 비밀번호 자리 `__DB_PASSWORD__` |
| `health.html` | ALB 상태 검사 경로 `/health.html` (로그인 리디렉션 없이 200) |
| `branding/` | DVWA와 같은 상대경로의 교체 파일. 원본은 고치지 않고 덮어씀 |
| `cnb_seed.sql` | 합성 고객 데이터(S등급). `gen_seed.py`로 생성 |

DVWA는 커밋 `a1978a2fed195acd093010af6395f86a281537ca`에 고정합니다. `branding/`의 PHP 파일은 이 커밋의 원본을 바탕으로 만들었으므로 다른 커밋을 쓰면 화면이 깨질 수 있습니다.

## 1. 파일 전송 (승민 PC, 4.6 순서6 이후)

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

## 2. 설치 (웹서버, 4.6 순서7~8 설치 모드)

패키지와 DVWA를 받아야 하므로 설치 모드에서 실행합니다.

```bash
sudo apt-get update
sudo apt-get install -y apache2 php php-mysqli php-gd mariadb-server git
sudo service mariadb start
sudo service apache2 start
sudo git clone https://github.com/digininja/DVWA.git /var/www/html/DVWA
sudo git -C /var/www/html/DVWA checkout a1978a2fed195acd093010af6395f86a281537ca
```

## 3. DVWA 설정과 DB 계정

DB 비밀번호는 서버에서 만들고 설정 파일에만 넣습니다. 저장소에는 남지 않습니다. 사람은 `sudo mysql`로 접속하므로 비밀번호를 알 필요가 없습니다.

```bash
sudo cp /tmp/cnb-web/dvwa-config.php /var/www/html/DVWA/config/config.inc.php
DB_PASSWORD=$(openssl rand -hex 16)
sudo mysql -e "CREATE USER 'dvwa'@'localhost' IDENTIFIED BY '$DB_PASSWORD'; GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'localhost';"
sudo sed -i "s/__DB_PASSWORD__/$DB_PASSWORD/" /var/www/html/DVWA/config/config.inc.php
unset DB_PASSWORD
sudo chown -R www-data:www-data /var/www/html/DVWA/hackable/uploads /var/www/html/DVWA/config
```

## 4. CNB 화면, 상태 검사 페이지, HTTPS

```bash
sudo cp -r /tmp/cnb-web/branding/* /var/www/html/DVWA/
sudo cp /tmp/cnb-web/health.html /var/www/html/health.html
sudo a2enmod ssl
sudo a2ensite default-ssl
sudo service apache2 reload
```

인증서는 Apache 설치 때 만들어지는 자체 서명 인증서(snakeoil)를 씁니다. 아래 파일이 없으면 다음 줄로 만듭니다.

```bash
ls /etc/ssl/certs/ssl-cert-snakeoil.pem
sudo make-ssl-cert generate-default-snakeoil --force-overwrite && sudo service apache2 reload
```

## 5. DB 생성(Create / Reset Database)과 합성 데이터 시딩

setup.php의 Create / Reset Database와 같은 동작을 curl로 실행하고, users 행 수가 `5`(DVWA 기본 계정)인지 본 뒤 시딩합니다.

```bash
cd /tmp && rm -f dvwa_cookie
SETUP_TOKEN=$(curl -s -c dvwa_cookie http://localhost/DVWA/setup.php | grep -o "user_token' value='[0-9a-f]*" | grep -o "[0-9a-f]\{32\}")
curl -s -o /dev/null -b dvwa_cookie -d "create_db=Create+%2F+Reset+Database&user_token=$SETUP_TOKEN" http://localhost/DVWA/setup.php
sudo mysql dvwa -e "SELECT COUNT(*) FROM users"
sudo mysql dvwa < /tmp/cnb-web/cnb_seed.sql
```

> **주의**: Create / Reset Database는 users 테이블을 지우고 다시 만듭니다. 시연 중 누군가 setup.php에서 이 버튼을 누르면 추가 컬럼과 합성 데이터가 사라집니다. 그때는 5장의 다섯 줄을 다시 실행합니다.

## 6. 확인

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost/health.html
curl -sk -o /dev/null -w "%{http_code}\n" https://localhost/health.html
sudo mysql --default-character-set=utf8mb4 dvwa -e "SELECT user_id, first_name, last_name, acct_no, rrn_masked FROM users WHERE user_id >= 101 LIMIT 3"
```

- 두 curl 모두 `200`
- 조회 결과에 CNB 고객 행(101번부터)이 나옴
- VPN 접속 PC 브라우저에서 `https://<ALB DNS>/DVWA/` 로그인(admin / password) 후 화면 좌측 하단 Security Level이 `low`

ALB DNS는 승민 PC에서 `terraform output -raw web_server_alb_dns_name`으로 확인합니다.

## 7. Before 화면 확보 (4.1·4.2 Before 자료)

Web ACL을 ALB에서 뗀 상태(`enable_web_acl_association = false`)에서 로그인 후 아래 주소를 열고 화면을 저장합니다.

1. 정상 조회: `/DVWA/vulnerabilities/sqli/?id=101&Submit=Submit`
2. 계좌·주민번호 자리 노출(시나리오6): `/DVWA/vulnerabilities/sqli/?id=1' UNION SELECT acct_no, rrn_masked FROM users-- -&Submit=Submit`
3. 반사형 XSS: `/DVWA/vulnerabilities/xss_r/?name=<script>alert(1)</script>`

Web ACL을 붙인 뒤 같은 주소가 403이 되는 화면이 After 자료입니다(4.2).

## 합성 데이터 다시 만들기 (승민 PC)

```bash
python -m pip install -r scripts/web/requirements.txt
python scripts/web/gen_seed.py
python -m unittest discover -s scripts/web/tests
```
