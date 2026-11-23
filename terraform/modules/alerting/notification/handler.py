import base64
import gzip
import json
import os
import urllib.error
import urllib.request
from collections import Counter
from urllib.parse import urlsplit


def firewall_messages(data):
    batch = json.loads(gzip.decompress(base64.b64decode(data)))
    if batch.get("messageType") != "DATA_MESSAGE":
        return []

    waf = batch["logGroup"].startswith("aws-waf-logs-")
    rules = Counter()
    for record in batch["logEvents"]:
        log = json.loads(record["message"])
        if waf:
            kind = "차단"
            rule = log.get("terminatingRuleId", "?")
            ip = log.get("httpRequest", {}).get("clientIp")
        else:
            event = log.get("event", {})
            alert = event.get("alert", {})
            kind = "차단" if alert.get("action") == "blocked" else "탐지"
            rule = alert.get("signature_id", "?")
            ip = event.get("src_ip")
        rules[(kind, str(rule)[:120], ip or "미상")] += 1

    if not rules:
        return []
    title = "WAF | 차단 로그" if waf else "NFW | 알림 로그"
    lines = [f"{title} {rules.total()}건"]
    for (kind, rule, ip), count in rules.most_common(5):
        entry = rule if waf else f"{kind} | {rule}"
        lines.append(f"{entry} | 출발지 {ip} | {count}건")
    if len(rules) > 5:
        lines.append(f"그 외 {len(rules) - 5}개 조합")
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
            result.append(
                f"CloudWatch | {alarm['AlarmName']} | "
                f"{alarm.get('NewStateValue', '?')}\n"
                f"{alarm.get('NewStateReason', '')}"
            )
    return result


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def handler(event, context):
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
