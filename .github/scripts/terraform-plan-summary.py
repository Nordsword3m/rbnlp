import os
from pathlib import Path
import sys


def main():
    plan_path, summary_path = map(Path, sys.argv[1:])
    plan = plan_path.read_text(encoding="utf-8")
    heading = (
        "## Terraform plan for approval\n\n"
        f"Commit: `{os.environ['GITHUB_SHA']}`\n\n"
        "Review the complete plan below before approving the `terraform-apply` "
        "environment. The saved plan expires after one day. Terraform redacts "
        "values marked sensitive; other values may still be sensitive.\n\n"
    )
    summary = heading + "".join(f"    {line}\n" for line in plan.splitlines())
    if len(summary.encode("utf-8")) > 900_000:
        raise SystemExit("Plan exceeds the summary size limit; no apply approval will be requested.")
    with summary_path.open("a", encoding="utf-8") as output:
        output.write(summary)


if __name__ == "__main__":
    main()
