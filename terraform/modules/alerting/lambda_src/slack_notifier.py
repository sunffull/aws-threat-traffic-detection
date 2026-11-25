import json
import os
import time
import urllib.error
import urllib.request
from collections import Counter
from html import escape
from urllib.parse import urlsplit

QUERY_WINDOW_SECONDS = 300
QUERY_SAMPLE_LIMIT = 200
QUERY_POLL_SECONDS = 10


def display(value, limit=100):
    text = " ".join(str(value or "미상").split())
    if len(text) > limit:
        text = text[:limit - 1] + "…"
    return escape(text, quote=False)


def waf_child_rule(log):
    rule = log.get("terminatingRuleId")
    if rule == "Default_Action" or log.get("terminatingRuleType") not in (None, "GROUP", "MANAGED_RULE_GROUP"):
        return None
    candidates = []
    for group in log.get("ruleGroupList") or []:
        child = group.get("terminatingRule") or {}
        if child.get("action") != "BLOCK" or not child.get("ruleId"):
            continue
        if rule and group.get("ruleGroupId") == rule:
            return child["ruleId"]
        candidates.append(child["ruleId"])
    return candidates[0] if len(candidates) == 1 else None


def waf_block_detail(log):
    if log.get("action") != "BLOCK":
        return None
    request = log.get("httpRequest") or {}
    path = (request.get("uri") or "").partition("?")[0].partition("#")[0]
    return log.get("terminatingRuleId"), waf_child_rule(log), request.get("clientIp"), path


def network_firewall_detail(log):
    event = log.get("event") or {}
    alert = event.get("alert") or {}
    if not alert:
        return None
    action = "차단" if alert.get("action") == "blocked" else "탐지"
    rule = f"{action} SID {alert['signature_id']}" if alert.get("signature_id") else f"{action} (기본 동작)"
    return rule, alert.get("signature"), event.get("src_ip"), event.get("dest_ip")


def recent_logs(logs_client, log_group, is_waf, now):
    block_filter = '| filter action = "BLOCK" ' if is_waf else ""
    query_id = logs_client.start_query(
        logGroupName=log_group,
        startTime=int(now) - QUERY_WINDOW_SECONDS,
        endTime=int(now),
        queryString=f"fields @message {block_filter}| sort @timestamp desc | limit {QUERY_SAMPLE_LIMIT}",
    )["queryId"]
    for _ in range(QUERY_POLL_SECONDS):
        time.sleep(1)
        result = logs_client.get_query_results(queryId=query_id)
        if result["status"] == "Complete":
            return [
                json.loads(field["value"])
                for row in result["results"] for field in row if field["field"] == "@message"
            ]
        if result["status"] not in ("Scheduled", "Running"):
            break
    raise RuntimeError("Logs Insights query did not complete")


def log_summary(logs_client, log_group, now):
    is_waf = log_group.startswith("aws-waf-logs-")
    get_detail = waf_block_detail if is_waf else network_firewall_detail
    logs = recent_logs(logs_client, log_group, is_waf, now)
    counts = Counter(detail for detail in map(get_detail, logs) if detail)
    if not counts:
        return "최근 5분 로그에서 차단·탐지 기록을 찾지 못했습니다."
    lines = [f"최근 5분 상위 조합 (표본 {counts.total()}건)"]
    for (rule, rule_name, ip, target), count in counts.most_common(5):
        label = f"{display(rule)} / {display(rule_name)}" if rule_name else display(rule)
        lines.append(f"{label} | 출발지 {display(ip)} | {'경로' if is_waf else '목적지'} {display(target, 120)} | {count}건")
    if len(counts) > 5:
        lines.append(f"그 외 {len(counts) - 5}개 조합")
    return "\n".join(lines)


def alarm_message(alarm, logs_client, now):
    text = (
        f"CloudWatch | {alarm['AlarmName']} | {alarm.get('NewStateValue', '?')}\n"
        f"{alarm.get('NewStateReason', '')}"
    )
    log_groups = json.loads(os.environ.get("ALARM_LOG_GROUPS") or "{}")
    log_group = log_groups.get((alarm.get("Trigger") or {}).get("MetricName"))
    if not log_group:
        return text
    try:
        detail = log_summary(logs_client, log_group, now)
    except Exception:
        detail = "상세 로그 조회 실패. CloudWatch Logs에서 직접 확인하세요."
    return f"{text}\n{detail}"


def messages(event, logs_client=None, now=None):
    if event.get("source") == "aws.guardduty":
        item = event["detail"]
        action = item.get("service", {}).get("action", {})
        connection = action.get("networkConnectionAction", {})
        direction = connection.get("connectionDirection")
        ip = action.get("awsApiCallAction", {}).get("remoteIpDetails", {}).get("ipAddressV4")
        if direction == "INBOUND":
            ip = connection.get("remoteIpDetails", {}).get("ipAddressV4")
        elif direction == "OUTBOUND":
            ip = connection.get("localIpDetails", {}).get("ipAddressV4")
        return [
            f"GuardDuty | 심각도 {item.get('severity', '?')} | "
            f"{item.get('title') or item.get('type', 'Finding')}\n"
            f"출발지: {ip or '미상'} | 리전: {event.get('region', '?')} | ID: {item.get('id', '?')}"
        ]
    result = []
    for record in event.get("Records", []):
        if record.get("EventSource") != "aws:sns":
            continue
        raw = record["Sns"]["Message"]
        try:
            alarm = json.loads(raw)
        except ValueError:
            continue
        if isinstance(alarm, dict) and alarm.get("AlarmName") and alarm.get("NewStateValue") == "ALARM":
            result.append(alarm_message(alarm, logs_client, now or time.time()))
    return result


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def send_slack_notifications(event, context):
    import boto3

    pending = messages(event, boto3.client("logs"))
    if not pending:
        return {"sent": 0}

    parameter = boto3.client("ssm").get_parameter(
        Name=os.environ["SLACK_WEBHOOK_PARAMETER_NAME"],
        WithDecryption=True,
    )["Parameter"]
    if parameter["Type"] != "SecureString":
        raise ValueError("Webhook parameter must be SecureString")
    url = parameter["Value"].strip()
    endpoint = urlsplit(url)
    if (endpoint.netloc != "hooks.slack.com" or endpoint.scheme != "https"
            or not endpoint.path.startswith("/services/")):
        raise ValueError("Invalid Slack webhook endpoint")
    opener = urllib.request.build_opener(NoRedirect)
    for message in pending:
        request = urllib.request.Request(
            url,
            data=json.dumps({
                "text": message[:3000], "mrkdwn": False, "unfurl_links": False,
                "unfurl_media": False,
            }).encode(),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with opener.open(request, timeout=4) as response:
                if response.read(32).strip() != b"ok":
                    raise RuntimeError("Unexpected Slack response")
        except urllib.error.HTTPError as exc:
            raise RuntimeError(f"Slack delivery failed (HTTP {exc.code})") from None
        except (OSError, ValueError):
            raise RuntimeError("Slack connection failed") from None
    return {"sent": len(pending)}
