import json
import sys


PROTECTED_ADDRESSES = {
    "aws_iam_role.github_actions_apply",
    "aws_iam_role_policy.github_actions_apply",
}


def main():
    try:
        plan = json.load(sys.stdin)
        changes = plan["resource_changes"]
        if not isinstance(changes, list):
            raise ValueError("resource_changes is not a list")
        for resource in changes:
            address = resource["address"]
            previous_address = resource.get("previous_address")
            actions = resource["change"]["actions"]
            if not isinstance(actions, list) or not actions:
                raise ValueError("invalid resource actions")
            if (
                address in PROTECTED_ADDRESSES
                or previous_address in PROTECTED_ADDRESSES
            ) and actions != ["no-op"]:
                print(
                    "::error::The apply role cannot modify itself. Update its role "
                    "and policy from a trusted workstation using a reviewed plan, "
                    "then dispatch a new workflow run. See README.md.",
                    file=sys.stderr,
                )
                return 1
    except (ValueError, KeyError, TypeError) as error:
        print(f"::error::Cannot validate Terraform plan: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
