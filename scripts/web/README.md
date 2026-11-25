# CNB 실습 웹앱 설치 (WBS 4.0)

웹서버(`internal-web-server`, Ubuntu 26.04)에 Apache·PHP·MariaDB·DVWA를 올리고 CNB 가상은행 화면과 합성 데이터를 얹는 절차입니다.
명령은 한 줄씩 복사해 실행합니다. 오류가 나면 그 줄부터 다시 합니다.

패키지와 DVWA는 내부망과 연결이 없는 빌드 환경(계정 기본 VPC)에서 골든 AMI로 미리 만들고(0절), 웹서버는 그 AMI로 띄웁니다. 그래서 내부망 웹서버에는 인터넷 경로를 열지 않습니다(전자금융감독규정 제15조①3호). AMI에는 공개 패키지와 공개 DVWA 코드만 넣고, DB 비밀번호·합성 데이터·저장소 파일은 넣지 않습니다.

| 시점 | 실행 절 |
|---|---|
| 예행 전 1회 (승민 PC) | 0 |
| 예행·시연일 웹서버 준비 (4.6 순서7~8) | 1 → 3 → 4 → 5 → 6 |
| AMI를 쓸 수 없을 때만 (대비책) | `install_mode = true`로 apply → 1 → 2 → 3 → 4 → 5 → 6 → `install_mode = false`로 apply |

| 파일 | 용도 |
|---|---|
| `dvwa-config.php` | DVWA 설정. 보안 수준 low, DB 비밀번호 자리 `__DB_PASSWORD__` |
| `health.html` | ALB 상태 검사 경로 `/health.html` (로그인 리디렉션 없이 200) |
| `branding/` | DVWA와 같은 상대경로의 교체 파일. 원본은 고치지 않고 덮어씀 |
| `cnb_seed.sql` | 합성 고객 데이터(S등급). `gen_seed.py`로 생성 |
| `build_web_ami.sh` | 골든 AMI 빌드 EC2의 user-data. 패키지·DVWA 설치와 정리 뒤 스스로 종료 |

DVWA는 커밋 `a1978a2fed195acd093010af6395f86a281537ca`에 고정합니다. `branding/`의 PHP 파일은 이 커밋의 원본을 바탕으로 만들었으므로 다른 커밋을 쓰면 화면이 깨질 수 있습니다.

## 0. 골든 AMI 빌드 (승민 PC Git Bash, 예행 전 1회)

빌드 EC2는 계정 기본 VPC에 띄우고, 인바운드 규칙이 없는 전용 SG(아웃바운드 80·443만), 키 페어와 IAM 역할 없이, IMDSv2만 쓰도록 만듭니다. 계정 가드레일(`cnb-guardrails`)이 시작할 때 공인 IP를 자동으로 붙이는 것을 막으므로, 공인 IP 없이 띄운 뒤 EIP를 붙이고 빌드가 끝나면 바로 해제합니다. 저장소 루트에서 같은 터미널로 실행합니다. 예상 요금은 빌드 1회 100원 안팎, 스냅샷 보관 월 600원 안팎입니다.

```bash
export AWS_DEFAULT_REGION=ap-northeast-2
file scripts/web/build_web_ami.sh
VPC_ID=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query "Vpcs[0].VpcId" --output text)
SUBNET_ID=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC_ID Name=default-for-az,Values=true Name=availability-zone,Values=ap-northeast-2a --query "Subnets[0].SubnetId" --output text)
BASE_AMI=$(aws ec2 describe-images --owners 099720109477 --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028" --query "Images[0].ImageId" --output text)
echo "$VPC_ID $SUBNET_ID $BASE_AMI"
```

`file` 결과에 `CRLF`가 없고, 마지막 줄에 `None`이 없어야 합니다.

```bash
SG_ID=$(aws ec2 create-security-group --group-name cnb-web-ami-build --description "CNB web AMI build, no inbound" --vpc-id "$VPC_ID" --query GroupId --output text)
aws ec2 revoke-security-group-egress --group-id "$SG_ID" --ip-permissions '[{"IpProtocol":"-1","IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]'
aws ec2 authorize-security-group-egress --group-id "$SG_ID" --ip-permissions '[{"IpProtocol":"tcp","FromPort":80,"ToPort":80,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]},{"IpProtocol":"tcp","FromPort":443,"ToPort":443,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]'
```

```bash
BUILD_ID=$(aws ec2 run-instances --image-id "$BASE_AMI" --instance-type t3.medium --subnet-id "$SUBNET_ID" --security-group-ids "$SG_ID" --no-associate-public-ip-address --instance-initiated-shutdown-behavior stop --credit-specification CpuCredits=standard --metadata-options HttpTokens=required,HttpEndpoint=enabled --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"Encrypted":true,"VolumeType":"gp3","DeleteOnTermination":true}}]' --user-data file://scripts/web/build_web_ami.sh --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=cnb-web-ami-build}]' 'ResourceType=volume,Tags=[{Key=Name,Value=cnb-web-ami-build-root}]' --query "Instances[0].InstanceId" --output text)
aws ec2 wait instance-running --instance-ids "$BUILD_ID"
ALLOC_ID=$(aws ec2 allocate-address --domain vpc --tag-specifications 'ResourceType=elastic-ip,Tags=[{Key=Name,Value=cnb-web-ami-build}]' --query AllocationId --output text)
aws ec2 associate-address --instance-id "$BUILD_ID" --allocation-id "$ALLOC_ID"
echo "$BUILD_ID $ALLOC_ID $SG_ID"
```

마지막 줄의 ID 세 개를 메모합니다. 루트 볼륨은 계정의 EBS 기본 키(`alias/aws/ebs`)로 암호화되므로 AMI도 같은 키를 씁니다. 3.3 고객 관리형 키는 destroy 때 삭제 대기에 들어가므로 AMI에 쓰지 않습니다.

빌드가 끝나면 서버가 스스로 종료합니다. 아래 `grep` 결과가 1 이상이어야 성공입니다.

```bash
aws ec2 wait instance-stopped --instance-ids "$BUILD_ID" || aws ec2 wait instance-stopped --instance-ids "$BUILD_ID"
aws ec2 get-console-output --instance-id "$BUILD_ID" --latest --output text | grep -c CNB_AMI_BUILD_OK
aws ec2 disassociate-address --association-id "$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query "Addresses[0].AssociationId" --output text)"
aws ec2 release-address --allocation-id "$ALLOC_ID"
```

waiter가 20분 안에 끝나지 않거나 `grep` 결과가 0이면 `aws ec2 get-console-output --instance-id "$BUILD_ID" --latest --output text | tail -40`으로 실패한 줄을 확인합니다. 다시 빌드할 때는 EIP를 해제하고 인스턴스를 terminate한 뒤 위 run-instances부터 실행합니다.

```bash
GOLDEN_AMI=$(aws ec2 create-image --instance-id "$BUILD_ID" --name "cnb-web-golden-$(date +%Y%m%d-%H%M)" --description "CNB web base: apache php mariadb DVWA a1978a2, no data" --tag-specifications 'ResourceType=image,Tags=[{Key=Name,Value=cnb-web-golden}]' 'ResourceType=snapshot,Tags=[{Key=Name,Value=cnb-web-golden}]' --query ImageId --output text)
aws ec2 wait image-available --image-ids "$GOLDEN_AMI" || aws ec2 wait image-available --image-ids "$GOLDEN_AMI"
aws ec2 describe-images --image-ids "$GOLDEN_AMI" --query "Images[0].{state:State,public:Public,encrypted:BlockDeviceMappings[0].Ebs.Encrypted}"
printf 'GOLDEN_AMI=%s\n' "$GOLDEN_AMI"
```

`state`가 `available`, `public`이 `false`, `encrypted`가 `true`여야 합니다. AMI ID는 시연일 tfvars의 `web_server_ami_id`에만 적습니다.

```bash
aws ec2 terminate-instances --instance-ids "$BUILD_ID"
aws ec2 wait instance-terminated --instance-ids "$BUILD_ID"
aws ec2 delete-security-group --group-id "$SG_ID"
aws ec2 describe-instances --filters Name=tag:Name,Values=cnb-web-ami-build Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].InstanceId" --output text
aws ec2 describe-addresses --filters Name=tag:Name,Values=cnb-web-ami-build --query "Addresses[].AllocationId" --output text
```

마지막 두 줄이 빈 줄이어야 빌드 리소스가 모두 정리된 것입니다. AMI와 스냅샷은 5.3에서 지웁니다.

```bash
aws ec2 deregister-image --image-id "<GOLDEN_AMI>"
aws ec2 delete-snapshot --snapshot-id "$(aws ec2 describe-snapshots --owner-ids self --filters Name=tag:Name,Values=cnb-web-golden --query "Snapshots[0].SnapshotId" --output text)"
```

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

## 2. 설치 (대비책: 골든 AMI를 쓸 수 없을 때만, 설치 모드)

골든 AMI로 띄운 웹서버는 이 절을 건너뜁니다. AMI를 쓸 수 없을 때만 `web_server_ami_id`를 비우고 `install_mode = true`로 apply한 뒤 실행하고, 6절까지 마치면 `install_mode = false`로 apply해 인터넷 경로를 회수합니다.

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
