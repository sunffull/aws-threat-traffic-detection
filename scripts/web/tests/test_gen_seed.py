import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gen_seed import build_customer_rows, render_seed_sql

MASKED_RRN_PATTERN = re.compile(r"^\d{6}-[1-4]\*{6}$")


class TestGenSeed(unittest.TestCase):
    def setUp(self):
        self.rows = build_customer_rows()

    def test_user_ids_start_at_101_and_are_unique(self):
        user_ids = [row["user_id"] for row in self.rows]
        self.assertTrue(all(user_id >= 101 for user_id in user_ids))
        self.assertEqual(len(user_ids), len(set(user_ids)))

    def test_account_numbers_use_fictional_bank_code(self):
        for row in self.rows:
            self.assertTrue(row["acct_no"].startswith("999"))
            self.assertLessEqual(len(row["acct_no"]), 20)

    def test_rrn_is_masked(self):
        for row in self.rows:
            self.assertRegex(row["rrn_masked"], MASKED_RRN_PATTERN)

    def test_output_is_deterministic(self):
        self.assertEqual(render_seed_sql(self.rows), render_seed_sql(build_customer_rows()))


if __name__ == "__main__":
    unittest.main()
