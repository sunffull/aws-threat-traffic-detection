import base64
import gzip
import json
import os
import urllib.error
import urllib.request
from collections import Counter
from html import escape
from urllib.parse import urlsplit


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
    rule = f"{action} SID {alert.get('signature_id') or '미상'}"
    return rule, alert.get("signature"), event.get("src_ip"), event.get("dest_ip")


def firewall_messages(data):
    batch = json.loads(gzip.decompress(base64.b64decode(data)))
    if batch.get("messageType") != "DATA_MESSAGE":
        return []
    group = batch["logGroup"]
    if group.startswith("aws-waf-logs-"):
        get_detail, heading, target_label = waf_block_detail, "WAF | 차단 로그", "경로"
    elif group.endswith("/nfw-alert"):
        get_detail, heading, target_label = network_firewall_detail, "NFW | 로그", "목적지"
    else:
        return []

    counts = Counter()
    for record in batch["logEvents"]:
        detail = get_detail(json.loads(record["message"]))
        if detail:
            counts[detail] += 1

    if not counts:
        return []
    lines = [f"{heading} {counts.total()}건"]
    for (rule, rule_name, ip, target), count in counts.most_common(5):
        label = f"{display(rule)} / {display(rule_name)}" if rule_name else display(rule)
        lines.append(f"{label} | 출발지 {display(ip)} | {target_label} {display(target, 120)} | {count}건")
    if len(counts) > 5:
        lines.append(f"그 외 {len(counts) - 5}개 조합")
    return ["\n".join(lines)]


def messages(event):
    if "awslogs" in event:
        return firewall_messages(event["awslogs"]["data"])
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
        if isinstance(alarm, dict) and alarm.get("AlarmName"):
            trigger = alarm.get("Trigger") or {}
            if trigger.get("MetricName") == "NetworkFirewallBlockedAlerts" and alarm.get("NewStateValue") != "ALARM":
                continue
            result.append(
                f"CloudWatch | {alarm['AlarmName']} | "
                f"{alarm.get('NewStateValue', '?')}\n"
                f"{alarm.get('NewStateReason', '')}"
            )
    return result


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def send_slack_notifications(event, context):
    pending = messages(event)
    if not pending:
        return {"sent": 0}
    import boto3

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
