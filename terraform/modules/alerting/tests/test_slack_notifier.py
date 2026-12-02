import json
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lambda_src"))
import slack_notifier
from slack_notifier import build_slack_messages, lambda_handler

NFW_GROUP = "/cnb/nfw-alert"
WAF_GROUP = "aws-waf-logs-cnb"
ALARM_LOG_GROUPS = json.dumps({
    "NetworkFirewallBlockedAlerts": NFW_GROUP,
    "NetworkFirewallDetectedAlerts": NFW_GROUP,
    "WafBlockedRequests": WAF_GROUP,
})


class FakeLogs:
    def __init__(self, records, statuses=("Running", "Complete")):
        self.records = records
        self.statuses = list(statuses)
        self.queries = []

    def start_query(self, **kwargs):
        self.queries.append(kwargs)
        return {"queryId": "query-1"}

    def get_query_results(self, queryId):
        status = self.statuses.pop(0)
        rows = [[{"field": "@message", "value": json.dumps(record)}] for record in self.records]
        return {"status": status, "results": rows if status == "Complete" else []}


def alarm_event(metric, name, state="ALARM"):
    alarm = {"AlarmName": name, "NewStateValue": state, "NewStateReason": "Threshold Crossed",
             "Trigger": {"MetricName": metric}}
    return {"Records": [{"EventSource": "aws:sns", "Sns": {"Message": json.dumps(alarm)}}]}


def nfw(action, signature_id, signature, src="10.8.1.10", dest="10.1.0.10"):
    alert = {"action": action, "signature": signature}
    if signature_id:
        alert["signature_id"] = signature_id
    return {"event": {"src_ip": src, "dest_ip": dest, "alert": alert}}


@patch.dict(os.environ, ALARM_LOG_GROUPS=ALARM_LOG_GROUPS)
@patch.object(slack_notifier.time, "sleep", lambda seconds: None)
class SlackNotificationsTest(unittest.TestCase):
    def test_waf_alarm_adds_blocking_rule_and_request_path(self):
        request = {
            "action": "BLOCK",
            "terminatingRuleId": "common",
            "ruleGroupList": [{"terminatingRule": {"action": "BLOCK", "ruleId": "SizeLimit"}}],
            "httpRequest": {"clientIp": "192.0.2.10", "uri": "/customers?id=1", "args": "private"},
        }
        logs = FakeLogs([request])
        [text] = build_slack_messages(
            alarm_event("WafBlockedRequests", "cnb-waf_blocked"), logs, now=1_800_000_000,
        )
        self.assertEqual(text, "CloudWatch | cnb-waf_blocked | ALARM\nThreshold Crossed\n"
                               "최근 5분 상위 조합 (표본 1건)\n"
                               "common / SizeLimit | 출발지 192.0.2.10 | 경로 /customers | 1건")
        self.assertEqual(logs.queries[0]["logGroupName"], WAF_GROUP)
        self.assertEqual(logs.queries[0]["endTime"] - logs.queries[0]["startTime"], 300)
        self.assertIn('| filter action = "BLOCK" |', logs.queries[0]["queryString"])

    def test_detection_alarm_reports_scenario1_and_default_drop(self):
        detection = nfw("allowed", 1000101, "CNB attacker TCP attempt")
        default_drop = nfw("blocked", None, "aws:alert_strict action")
        logs = FakeLogs([detection, detection, default_drop])
        [text] = build_slack_messages(
            alarm_event("NetworkFirewallDetectedAlerts", "cnb-network_firewall_detected"),
            logs, now=1_800_000_000,
        )
        self.assertIn("탐지 SID 1000101 / CNB attacker TCP attempt | 출발지 10.8.1.10 | 목적지 10.1.0.10 | 2건", text)
        self.assertIn("차단 (기본 동작) / aws:alert_strict action | 출발지 10.8.1.10 | 목적지 10.1.0.10 | 1건", text)
        self.assertNotIn("filter", logs.queries[0]["queryString"])

    def test_alarm_is_sent_even_when_log_query_fails(self):
        for statuses in (["Failed"], ["Running"] * 10):
            with self.subTest(statuses=statuses[0]):
                [text] = build_slack_messages(
                    alarm_event("NetworkFirewallBlockedAlerts", "cnb-network_firewall_blocked"),
                    FakeLogs([], statuses), now=1_800_000_000,
                )
                self.assertTrue(text.startswith("CloudWatch | cnb-network_firewall_blocked | ALARM"))
                self.assertTrue(text.endswith("상세 로그 조회 실패. CloudWatch Logs에서 직접 확인하세요."))

    @patch("boto3.client", side_effect=RuntimeError("Logs client unavailable"))
    def test_alarm_keeps_reason_when_logs_client_creation_fails(self, create_client):
        event = alarm_event("WafBlockedRequests", "cnb-waf_blocked")
        [message] = build_slack_messages(event)
        create_client.assert_called_once_with("logs")
        self.assertEqual(
            message,
            "CloudWatch | cnb-waf_blocked | ALARM\nThreshold Crossed\n"
            "상세 로그 조회 실패. CloudWatch Logs에서 직접 확인하세요.",
        )

    def test_only_alarm_transitions_are_sent(self):
        event = alarm_event("WafBlockedRequests", "cnb-waf_blocked", "OK")
        self.assertEqual(build_slack_messages(event, FakeLogs([])), [])
        self.assertEqual(build_slack_messages({"awslogs": {"data": ""}}, FakeLogs([])), [])

    @patch.dict(os.environ, SLACK_WEBHOOK_PARAMETER_NAME="/test/slack")
    @patch("urllib.request.build_opener")
    @patch("boto3.client")
    def test_guardduty_sample_reads_parameter_and_posts_once(self, aws_client, build_opener):
        parameter = {"Type": "SecureString", "Value": "https://hooks.slack.com" + "/services/test"}
        read_parameter = aws_client.return_value.get_parameter
        read_parameter.return_value = {"Parameter": parameter}
        send = build_opener.return_value.open
        send.return_value.__enter__.return_value.read.return_value = b"ok"
        event = {"source": "aws.guardduty", "detail": {"title": "[SAMPLE] Test", "severity": 8}}
        self.assertEqual(lambda_handler(event, None), {"sent": 1})
        aws_client.assert_called_once_with("ssm")
        read_parameter.assert_called_once_with(Name="/test/slack", WithDecryption=True)
        send.assert_called_once()
        self.assertIn("[SAMPLE] Test", json.loads(send.call_args.args[0].data)["text"])


if __name__ == "__main__":
    unittest.main()
