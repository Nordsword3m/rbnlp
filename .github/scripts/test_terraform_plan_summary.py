import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("terraform-plan-summary.py")


class TerraformPlanSummaryTests(unittest.TestCase):
    def run_summary(self, plan, summary):
        return subprocess.run(
            [sys.executable, str(SCRIPT), str(plan), str(summary)],
            env={**os.environ, "GITHUB_SHA": "abc123"},
            capture_output=True,
            text=True,
            check=False,
        )

    def test_summary_displays_complete_plan_as_indented_text(self):
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "plan.txt"
            summary = Path(directory) / "summary.md"
            plan.write_text("Plan: 1 to add\n```\n# terraform output\n", encoding="utf-8")
            result = self.run_summary(plan, summary)
            self.assertEqual(result.returncode, 0, result.stderr)
            text = summary.read_text(encoding="utf-8")
            self.assertIn("Commit: `abc123`", text)
            self.assertIn("    Plan: 1 to add\n    ```\n    # terraform output\n", text)

    def test_oversize_plan_fails_without_writing_a_partial_summary(self):
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "plan.txt"
            summary = Path(directory) / "summary.md"
            plan.write_text("x" * 900_000, encoding="utf-8")
            result = self.run_summary(plan, summary)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("exceeds the summary size limit", result.stderr)
            self.assertFalse(summary.exists())


if __name__ == "__main__":
    unittest.main()
