import json
from pathlib import Path
import subprocess
import sys
import unittest


SCRIPT = Path(__file__).with_name("check-apply-role-plan.py")


class CheckApplyRolePlanTests(unittest.TestCase):
    def run_check(self, plan):
        return subprocess.run(
            [sys.executable, str(SCRIPT)],
            input=plan,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_self_role_changes_are_rejected(self):
        for address in ("aws_iam_role.github_actions_apply", "aws_iam_role_policy.github_actions_apply"):
            for actions in (["create"], ["update"], ["delete"], ["delete", "create"]):
                with self.subTest(address=address, actions=actions):
                    plan = {"resource_changes": [{"address": address, "change": {"actions": actions}}]}
                    result = self.run_check(json.dumps(plan))
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("trusted workstation", result.stderr)

    def test_unchanged_role_and_other_changes_are_allowed(self):
        plan = {"resource_changes": [
            {"address": "aws_iam_role.github_actions_apply", "change": {"actions": ["no-op"]}},
            {"address": "aws_iam_role_policy.github_actions_apply", "change": {"actions": ["no-op"]}},
            {"address": "aws_ecr_lifecycle_policy.main", "change": {"actions": ["create"]}},
        ]}
        result = self.run_check(json.dumps(plan))
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_moved_self_role_changes_are_rejected(self):
        for previous_address in (
            "aws_iam_role.github_actions_apply",
            "aws_iam_role_policy.github_actions_apply",
        ):
            with self.subTest(previous_address=previous_address):
                plan = {"resource_changes": [{
                    "address": "aws_iam_role.renamed",
                    "previous_address": previous_address,
                    "change": {"actions": ["update"]},
                }]}
                result = self.run_check(json.dumps(plan))
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("trusted workstation", result.stderr)

    def test_invalid_plan_fails_closed(self):
        for plan in ("not json", "{}", '{"resource_changes": {}}', '{"resource_changes": [{}]}'):
            with self.subTest(plan=plan):
                result = self.run_check(plan)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Cannot validate Terraform plan", result.stderr)


if __name__ == "__main__":
    unittest.main()
