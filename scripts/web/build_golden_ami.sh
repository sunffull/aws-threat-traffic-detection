#!/bin/bash
set -euo pipefail

export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-ap-northeast-2}"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
USER_DATA="$SCRIPT_DIR/build_web_ami.sh"
USER_DATA_ARG=$(cygpath -m "$USER_DATA" 2>/dev/null || printf '%s' "$USER_DATA")
TFVARS="${1:-}"
NAME_TAG=cnb-web-ami-build
BASE_AMI_NAME=ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-20261028

BUILD_ID=""
ALLOC_ID=""
SG_ID=""
GOLDEN_AMI=""

step() { printf '\n[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
fail() { printf '\n[실패] %s\n' "$*" >&2; exit 1; }

cleanup() {
  local status=$?
  set +e
  if [ "$status" -ne 0 ] && [ -n "$BUILD_ID" ]; then
    printf '\n[진단] 빌드 EC2 콘솔 출력 마지막 40줄\n' >&2
    aws ec2 get-console-output --instance-id "$BUILD_ID" --latest --output text 2>/dev/null | tail -40 >&2
  fi
  if [ -n "$ALLOC_ID" ]; then
    local association
    association=$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query "Addresses[0].AssociationId" --output text 2>/dev/null)
    if [ -n "$association" ] && [ "$association" != "None" ]; then
      aws ec2 disassociate-address --association-id "$association"
    fi
    aws ec2 release-address --allocation-id "$ALLOC_ID" && step "EIP 해제"
  fi
  if [ -n "$BUILD_ID" ]; then
    aws ec2 terminate-instances --instance-ids "$BUILD_ID" > /dev/null
    aws ec2 wait instance-terminated --instance-ids "$BUILD_ID" && step "빌드 EC2 삭제"
  fi
  if [ -n "$SG_ID" ]; then
    for _ in 1 2 3 4 5 6; do
      aws ec2 delete-security-group --group-id "$SG_ID" > /dev/null 2>&1 && { step "빌드 SG 삭제"; break; }
      sleep 10
    done
  fi
  local left
  left=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$NAME_TAG" Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].InstanceId" --output text) || left="(조회 실패)"
  left+=$(aws ec2 describe-addresses --filters "Name=tag:Name,Values=$NAME_TAG" --query "Addresses[].AllocationId" --output text) || left+="(조회 실패)"
  left+=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=$NAME_TAG" --query "SecurityGroups[].GroupId" --output text) || left+="(조회 실패)"
  if [ -n "$left" ]; then
    printf '\n[주의] 빌드 리소스가 남아 있습니다: %s\n' "$left" >&2
  else
    step "빌드 리소스 정리 확인(남은 EC2·EIP·SG 없음)"
  fi
  if [ "$status" -eq 0 ]; then
    printf '\nGOLDEN_AMI=%s\n' "$GOLDEN_AMI"
  fi
  exit "$status"
}
trap cleanup EXIT

wait_repeat() {
  local waiter=$1 key=$2 value=$3 tries=$4
  for _ in $(seq "$tries"); do
    aws ec2 wait "$waiter" "$key" "$value" 2>/dev/null && return 0
  done
  return 1
}

step "사전 확인"
[ -f "$USER_DATA" ] || fail "$USER_DATA 가 없습니다"
if file "$USER_DATA" | grep -q CRLF; then
  fail "$USER_DATA 줄바꿈이 CRLF입니다. sed -i 's/\\r\$//' \"$USER_DATA\" 로 고친 뒤 다시 실행하세요"
fi
if [ -n "$TFVARS" ]; then
  [ -f "$TFVARS" ] || fail "tfvars 파일이 없습니다: $TFVARS"
  grep -q '^web_server_ami_id[[:space:]]*=' "$TFVARS" || fail "$TFVARS 에 web_server_ami_id 줄이 없습니다"
fi
aws sts get-caller-identity --query Arn --output text > /dev/null || fail "AWS 세션이 없습니다. aws login 후 다시 실행하세요"
if [ -n "$(aws ec2 describe-security-groups --filters "Name=group-name,Values=$NAME_TAG" --query "SecurityGroups[].GroupId" --output text)" ]; then
  fail "이전 빌드 SG($NAME_TAG)가 남아 있습니다. 지운 뒤 다시 실행하세요"
fi

VPC_ID=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query "Vpcs[0].VpcId" --output text)
SUBNET_ID=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" Name=default-for-az,Values=true "Name=availability-zone,Values=${AWS_DEFAULT_REGION}a" --query "Subnets[0].SubnetId" --output text)
BASE_AMI=$(aws ec2 describe-images --owners 099720109477 --filters "Name=name,Values=$BASE_AMI_NAME" --query "Images[0].ImageId" --output text)
for value in "$VPC_ID" "$SUBNET_ID" "$BASE_AMI"; do
  [ "$value" != "None" ] && [ -n "$value" ] || fail "기본 VPC·서브넷·Ubuntu AMI 조회 실패: $VPC_ID $SUBNET_ID $BASE_AMI"
done
step "기본 VPC $VPC_ID, 서브넷 $SUBNET_ID, 기준 AMI $BASE_AMI"

step "빌드 전용 SG 생성(인바운드 없음, 아웃바운드 80·443)"
SG_ID=$(aws ec2 create-security-group --group-name "$NAME_TAG" --description "CNB web AMI build, no inbound" --vpc-id "$VPC_ID" --query GroupId --output text)
aws ec2 revoke-security-group-egress --group-id "$SG_ID" --ip-permissions '[{"IpProtocol":"-1","IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]' > /dev/null
aws ec2 authorize-security-group-egress --group-id "$SG_ID" --ip-permissions '[{"IpProtocol":"tcp","FromPort":80,"ToPort":80,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]},{"IpProtocol":"tcp","FromPort":443,"ToPort":443,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]' > /dev/null

step "빌드 EC2 시작(공인 IP 없이, 키 페어·IAM 역할 없음, IMDSv2) — 여기서부터 과금"
BUILD_ID=$(aws ec2 run-instances --image-id "$BASE_AMI" --instance-type t3.medium --subnet-id "$SUBNET_ID" --security-group-ids "$SG_ID" --no-associate-public-ip-address --instance-initiated-shutdown-behavior stop --credit-specification CpuCredits=standard --metadata-options HttpTokens=required,HttpEndpoint=enabled --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"Encrypted":true,"VolumeType":"gp3","DeleteOnTermination":true}}]' --user-data "file://$USER_DATA_ARG" --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME_TAG}]" "ResourceType=volume,Tags=[{Key=Name,Value=$NAME_TAG-root}]" --query "Instances[0].InstanceId" --output text)
aws ec2 wait instance-running --instance-ids "$BUILD_ID"
ALLOC_ID=$(aws ec2 allocate-address --domain vpc --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$NAME_TAG}]" --query AllocationId --output text)
aws ec2 associate-address --instance-id "$BUILD_ID" --allocation-id "$ALLOC_ID" > /dev/null
step "빌드 EC2 $BUILD_ID, EIP $ALLOC_ID 연결. 설치가 끝나면 스스로 종료합니다(15~30분)"

wait_repeat instance-stopped --instance-ids "$BUILD_ID" 4 || fail "40분 안에 빌드가 끝나지 않았습니다"
aws ec2 get-console-output --instance-id "$BUILD_ID" --latest --output text | grep -q CNB_AMI_BUILD_OK || fail "빌드 스크립트가 끝까지 실행되지 않았습니다"
step "빌드 성공(CNB_AMI_BUILD_OK 확인)"

aws ec2 disassociate-address --association-id "$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query "Addresses[0].AssociationId" --output text)"
aws ec2 release-address --allocation-id "$ALLOC_ID"
ALLOC_ID=""
step "EIP 해제(빌드 EC2의 인터넷 연결 종료)"

step "AMI 생성(5~20분)"
GOLDEN_AMI=$(aws ec2 create-image --instance-id "$BUILD_ID" --name "cnb-web-golden-$(date +%Y%m%d-%H%M)" --description "CNB web base: apache php mariadb DVWA a1978a2, no data" --tag-specifications 'ResourceType=image,Tags=[{Key=Name,Value=cnb-web-golden}]' 'ResourceType=snapshot,Tags=[{Key=Name,Value=cnb-web-golden}]' --query ImageId --output text)
wait_repeat image-available --image-ids "$GOLDEN_AMI" 4 || fail "40분 안에 AMI가 available이 되지 않았습니다($GOLDEN_AMI)"
CHECK=$(aws ec2 describe-images --image-ids "$GOLDEN_AMI" --query "Images[0].[State,Public,BlockDeviceMappings[0].Ebs.Encrypted]" --output text)
[ "$(echo "$CHECK" | tr -s '[:space:]' ' ' | sed 's/ $//')" = "available False True" ] || fail "AMI 상태 확인 실패: $CHECK (기대값 available False True)"
step "AMI $GOLDEN_AMI 확인(available, 비공개, 암호화)"

if [ -n "$TFVARS" ]; then
  sed -i "s|^web_server_ami_id[[:space:]]*=.*|web_server_ami_id = \"$GOLDEN_AMI\"|" "$TFVARS"
  grep -q "^web_server_ami_id = \"$GOLDEN_AMI\"" "$TFVARS" || fail "tfvars 반영 실패: $TFVARS"
  step "$TFVARS 의 web_server_ami_id 갱신"
fi
