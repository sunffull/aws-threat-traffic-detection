import json
import os
import time
import urllib.error
import urllib.request
from collections import Counter
from html import escape
from typing import NamedTuple
from urllib.parse import urlsplit

import boto3

QUERY_WINDOW_SECONDS = 300
QUERY_SAMPLE_LIMIT = 200
QUERY_POLL_SECONDS = 10


def lambda_handler(event, context):
    messages = build_slack_messages(event)
    if not messages:
        return {"sent": 0}

    webhook_url = load_slack_webhook_url(boto3.client("ssm"))
    post_to_slack(webhook_url, messages)
    return {"sent": len(messages)}


def build_slack_messages(event, logs_client=None, now=None):
    if event.get("source") == "aws.guardduty":
        return [format_guardduty_finding(event["detail"], event.get("region", "?"))]

    return build_cloudwatch_alarm_messages(event.get("Records", []), logs_client, now)


def format_guardduty_finding(finding, region):
    action = finding.get("service", {}).get("action", {})
    source_ip = get_guardduty_source_ip(action)
    title = finding.get("title") or finding.get("type", "Finding")
    return (
        f"GuardDuty | 심각도 {finding.get('severity', '?')} | {title}\n"
        f"출발지: {source_ip or '미상'} | 리전: {region} | ID: {finding.get('id', '?')}"
    )


def get_guardduty_source_ip(action):
    connection = action.get("networkConnectionAction", {})
    direction = connection.get("connectionDirection")
    if direction == "INBOUND":
        return connection.get("remoteIpDetails", {}).get("ipAddressV4")
    if direction == "OUTBOUND":
        return connection.get("localIpDetails", {}).get("ipAddressV4")
    return action.get("awsApiCallAction", {}).get("remoteIpDetails", {}).get("ipAddressV4")


def build_cloudwatch_alarm_messages(records, logs_client, now):
    messages = []
    for record in records:
        if record.get("EventSource") != "aws:sns":
            continue

        sns_message = record["Sns"]["Message"]
        try:
            alarm = json.loads(sns_message)
        except ValueError:
            continue
        if not isinstance(alarm, dict) or not alarm.get("AlarmName"):
            continue
        if alarm.get("NewStateValue") == "ALARM":
            messages.append(format_cloudwatch_alarm(alarm, logs_client, now or time.time()))
    return messages


def format_cloudwatch_alarm(alarm, logs_client, now):
    alarm_text = (
        f"CloudWatch | {alarm['AlarmName']} | {alarm['NewStateValue']}\n"
        f"{alarm.get('NewStateReason', '')}"
    )
    log_groups_by_metric = json.loads(os.environ.get("ALARM_LOG_GROUPS") or "{}")
    metric_name = (alarm.get("Trigger") or {}).get("MetricName")
    log_group = log_groups_by_metric.get(metric_name)
    if not log_group:
        return alarm_text

    try:
        summary = summarize_firewall_logs(logs_client, log_group, now)
    except Exception:
        # 상세 로그는 보조 정보다. 조회 실패 시에도 알람 본문을 보낸다.
        summary = "상세 로그 조회 실패. CloudWatch Logs에서 직접 확인하세요."
    return f"{alarm_text}\n{summary}"


class FirewallLogEntry(NamedTuple):
    rule_label: str | None
    rule_detail: str | None
    source_ip: str | None
    request_path: str | None = None
    destination_ip: str | None = None


def summarize_firewall_logs(logs_client, log_group, now):
    is_waf = log_group.startswith("aws-waf-logs-")
    logs = query_recent_firewall_logs(logs_client, log_group, is_waf, now)
    parse_log = parse_waf_block if is_waf else parse_network_firewall_alert
    counts = Counter()
    for log in logs:
        entry = parse_log(log)
        if entry is not None:
            counts[entry] += 1

    if not counts:
        return "최근 5분 로그에서 차단·탐지 기록을 찾지 못했습니다."
    lines = [f"최근 5분 상위 조합 (표본 {counts.total()}건)"]
    for entry, count in counts.most_common(5):
        lines.append(format_firewall_summary_line(entry, count))
    if len(counts) > 5:
        lines.append(f"그 외 {len(counts) - 5}개 조합")
    return "\n".join(lines)


def query_recent_firewall_logs(logs_client, log_group, is_waf, now):
    query_stages = ["fields @message"]
    # 시나리오 1의 SID 1000101은 allowed로 기록되므로 NFW는 탐지와 차단을 함께 조회한다.
    if is_waf:
        query_stages.append('filter action = "BLOCK"')
    query_stages.append("sort @timestamp desc")
    query_stages.append(f"limit {QUERY_SAMPLE_LIMIT}")

    if logs_client is None:
        logs_client = boto3.client("logs")
    query_id = logs_client.start_query(
        logGroupName=log_group,
        startTime=int(now) - QUERY_WINDOW_SECONDS,
        endTime=int(now),
        queryString=" | ".join(query_stages),
    )["queryId"]
    for _ in range(QUERY_POLL_SECONDS):
        time.sleep(1)
        result = logs_client.get_query_results(queryId=query_id)
        if result["status"] == "Complete":
            return [
                json.loads(field["value"])
                for row in result["results"]
                for field in row
                if field["field"] == "@message"
            ]
        if result["status"] not in ("Scheduled", "Running"):
            break
    raise RuntimeError("Logs Insights query did not complete")


def parse_waf_block(log):
    if log.get("action") != "BLOCK":
        return None
    request = log.get("httpRequest") or {}
    uri = request.get("uri") or ""
    return FirewallLogEntry(
        rule_label=log.get("terminatingRuleId"),
        rule_detail=find_waf_blocking_child_rule(log),
        source_ip=request.get("clientIp"),
        request_path=uri.partition("?")[0].partition("#")[0],
    )


def find_waf_blocking_child_rule(log):
    rule_id = log.get("terminatingRuleId")
    if rule_id == "Default_Action" or log.get("terminatingRuleType") not in (
        None, "GROUP", "MANAGED_RULE_GROUP",
    ):
        return None

    candidates = []
    for group in log.get("ruleGroupList") or []:
        child_rule = group.get("terminatingRule") or {}
        if child_rule.get("action") != "BLOCK" or not child_rule.get("ruleId"):
            continue
        if rule_id and group.get("ruleGroupId") == rule_id:
            return child_rule["ruleId"]
        candidates.append(child_rule["ruleId"])

    # 그룹 ID가 다르면 BLOCK 후보가 하나일 때만 차단한 하위 룰을 특정할 수 있다.
    return candidates[0] if len(candidates) == 1 else None


def parse_network_firewall_alert(log):
    event = log.get("event") or {}
    alert = event.get("alert") or {}
    if not alert:
        return None

    action_label = "차단" if alert.get("action") == "blocked" else "탐지"
    signature_id = alert.get("signature_id")
    if signature_id:
        rule_label = f"{action_label} SID {signature_id}"
    else:
        rule_label = f"{action_label} (기본 동작)"
    return FirewallLogEntry(
        rule_label=rule_label,
        rule_detail=alert.get("signature"),
        source_ip=event.get("src_ip"),
        destination_ip=event.get("dest_ip"),
    )


def format_firewall_summary_line(entry, count):
    rule_label = format_slack_field(entry.rule_label)
    if entry.rule_detail:
        rule_label += f" / {format_slack_field(entry.rule_detail)}"
    if entry.request_path is not None:
        target_label = f"경로 {format_slack_field(entry.request_path, 120)}"
    else:
        target_label = f"목적지 {format_slack_field(entry.destination_ip, 120)}"
    source_ip = format_slack_field(entry.source_ip)
    return f"{rule_label} | 출발지 {source_ip} | {target_label} | {count}건"


def format_slack_field(value, limit=100):
    text = " ".join(str(value or "미상").split())
    if len(text) > limit:
        text = text[:limit - 1] + "…"
    return escape(text, quote=False)


def load_slack_webhook_url(ssm_client):
    parameter = ssm_client.get_parameter(
        Name=os.environ["SLACK_WEBHOOK_PARAMETER_NAME"],
        WithDecryption=True,
    )["Parameter"]
    if parameter["Type"] != "SecureString":
        raise ValueError("Webhook parameter must be SecureString")

    webhook_url = parameter["Value"].strip()
    endpoint = urlsplit(webhook_url)
    if (
        endpoint.scheme != "https"
        or endpoint.netloc != "hooks.slack.com"
        or not endpoint.path.startswith("/services/")
    ):
        raise ValueError("Invalid Slack webhook endpoint")
    return webhook_url


def post_to_slack(webhook_url, messages):
    opener = urllib.request.build_opener(NoRedirectHandler)
    for message in messages:
        payload = {
            "text": message[:3000],
            "mrkdwn": False,
            "unfurl_links": False,
            "unfurl_media": False,
        }
        request = urllib.request.Request(
            webhook_url,
            data=json.dumps(payload).encode(),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with opener.open(request, timeout=4) as response:
                if response.read(32).strip() != b"ok":
                    raise RuntimeError("Unexpected Slack response")
        except urllib.error.HTTPError as error:
            raise RuntimeError(f"Slack delivery failed (HTTP {error.code})") from None
        except (OSError, ValueError):
            raise RuntimeError("Slack connection failed") from None


class NoRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None
