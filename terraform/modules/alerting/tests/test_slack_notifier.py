import base64
import gzip
import json
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lambda_src"))
from slack_notifier import messages, send_slack_notifications


def log_event(group, records):
    batch = {
        "messageType": "DATA_MESSAGE",
        "logGroup": group,
        "logEvents": [{"message": json.dumps(record)} for record in records],
    }
    data = gzip.compress(json.dumps(batch).encode())
    return {"awslogs": {"data": base64.b64encode(data).decode()}}


class SlackNotificationsTest(unittest.TestCase):
    def test_waf_reports_only_the_blocking_rule_and_request_path(self):
        request = {
            "action": "BLOCK",
            "terminatingRuleId": "common",
            "ruleGroupList": [{"terminatingRule": {"action": "BLOCK", "ruleId": "SizeLimit"}}],
            "httpRequest": {"clientIp": "192.0.2.10", "uri": "/customers", "args": "private"},
        }
        event = log_event("aws-waf-logs-cnb", [request, dict(request, action="COUNT")])
        self.assertEqual(messages(event), [
            "WAF | 차단 로그 1건\ncommon / SizeLimit | 출발지 192.0.2.10 | 경로 /customers | 1건"
        ])

    def test_network_firewall_reports_detection_and_block_with_addresses(self):
        detection = {"event": {
            "src_ip": "10.8.1.10", "dest_ip": "10.1.0.10",
            "alert": {"signature_id": 1000101, "signature": "CNB attacker TCP attempt", "action": "allowed"},
        }}
        block = {"event": {
            "src_ip": "10.1.0.10", "dest_ip": "1.1.1.1",
            "alert": {"signature_id": 1000201, "signature": "CNB internal internet denied", "action": "blocked"},
        }}
        event = log_event("/cnb/nfw-alert", [detection, detection, block])
        self.assertEqual(messages(event), [
            "NFW | 로그 3건\n"
            "탐지 SID 1000101 / CNB attacker TCP attempt | 출발지 10.8.1.10 | 목적지 10.1.0.10 | 2건\n"
            "차단 SID 1000201 / CNB internal internet denied | 출발지 10.1.0.10 | 목적지 1.1.1.1 | 1건"
        ])
        self.assertEqual(len(messages(log_event("/cnb/nfw-alert", [detection]))), 1)
        self.assertEqual(messages(log_event("/cnb/nfw-flow", [detection])), [])

    def test_nfw_threshold_alarm_still_sends_on_alarm_transition(self):
        alarm = {
            "AlarmName": "cnb-network_firewall_blocked",
            "Trigger": {"MetricName": "NetworkFirewallBlockedAlerts"},
        }
        for state, expected_count in [("ALARM", 1), ("OK", 0)]:
            with self.subTest(state=state):
                payload = json.dumps(dict(alarm, NewStateValue=state))
                event = {"Records": [{"EventSource": "aws:sns", "Sns": {"Message": payload}}]}
                self.assertEqual(len(messages(event)), expected_count)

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
        self.assertEqual(send_slack_notifications(event, None), {"sent": 1})
        aws_client.assert_called_once_with("ssm")
        read_parameter.assert_called_once_with(Name="/test/slack", WithDecryption=True)
        self.assertIn("[SAMPLE] Test", json.loads(send.call_args.args[0].data)["text"])
