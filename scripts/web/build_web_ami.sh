#!/bin/bash
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive
DVWA_COMMIT=a1978a2fed195acd093010af6395f86a281537ca

timeout 600 bash -c 'until curl -sfI https://github.com > /dev/null; do sleep 5; done'

apt-get update
apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get install -y apache2 php php-mysqli php-gd mariadb-server git

git clone https://github.com/digininja/DVWA.git /var/www/html/DVWA
git -C /var/www/html/DVWA checkout "$DVWA_COMMIT"
test "$(git -C /var/www/html/DVWA rev-parse HEAD)" = "$DVWA_COMMIT"

test -f /etc/ssl/certs/ssl-cert-snakeoil.pem
a2enmod ssl
a2ensite default-ssl
systemctl enable apache2 mariadb

systemctl disable apt-daily.timer apt-daily-upgrade.timer
snap wait system seed.loaded
snap refresh --hold

echo CNB_AMI_BUILD_OK
cloud-init clean --logs --machine-id
poweroff
