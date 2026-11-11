import json
import os
import urllib.error
import urllib.request
from urllib.parse import urlsplit


def messages(event):
    if event.get("source") == "aws.guardduty":
        item = event["detail"]
        return [
            f"GuardDuty | 심각도 {item.get('severity', '?')} | "
            f"{item.get('title') or item.get('type', 'Finding')}\n"
            f"리전: {event.get('region', '?')} | ID: {item.get('id', '?')}"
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

    secret = boto3.client("secretsmanager").get_secret_value(
        SecretId=os.environ["SLACK_WEBHOOK_SECRET_ARN"]
    )
    url = secret["SecretString"].strip()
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
