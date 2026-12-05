# Manually plan and apply Terraform

This guide is for the existing **application stack** in `terraform/`, using Windows PowerShell from the repository root. Infrastructure changes can affect the live API and may delete resources or data. Review and approve the complete plan before applying.

The application stack uses an existing S3 backend with native locking. Do not run `terraform/bootstrap` or destroy the state bucket as part of this procedure. For a new environment or teardown, see the [bootstrap and teardown guide](terraform-bootstrap-and-teardown.md).

## 1. Prepare

- Use a trusted workstation with AWS CLI v2, Terraform 1.10 or later, and an AWS identity authorized to read and modify the intended infrastructure and access the S3 state and lock objects. A read-only plan role is not sufficient for an apply.
- Use a reviewed, trusted checkout with the intended configuration and variable values. Check the branch and any local changes before continuing:

  ```powershell
  git status --short --branch
  terraform version
  ```

- Prefer a suitably privileged IAM identity over the AWS account root user. Never commit or share credentials, state, or saved plans; plans can contain sensitive values even when output is marked sensitive.

## 2. Sign in to AWS

Start the browser login for the existing `rbnlp` profile and complete the sign-in:

```powershell
aws login --profile rbnlp
```

Check the profile's account and identity:

```powershell
aws sts get-caller-identity --profile rbnlp
```

Confirm that the account is `423623828513` and that the identity is the intended one. If login or identity verification fails, stop and resolve it before continuing.

Terraform previously could not read this profile directly, so export its temporary credentials into the current PowerShell session. Do not print or share the credential object.

```powershell
$json = aws configure export-credentials --profile rbnlp --format process
if ($LASTEXITCODE -ne 0) { throw "Credential export failed; sign in again." }
$c = $json | ConvertFrom-Json
if (-not $c.AccessKeyId -or -not $c.SecretAccessKey) {
    throw "Credential export returned incomplete credentials."
}

$env:AWS_ACCESS_KEY_ID = $c.AccessKeyId
$env:AWS_SECRET_ACCESS_KEY = $c.SecretAccessKey
Remove-Item Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
if ($c.SessionToken) { $env:AWS_SESSION_TOKEN = $c.SessionToken }
$env:AWS_REGION = "eu-west-2"

aws sts get-caller-identity
```

Check that this second command succeeds and reports the intended account and identity too. It verifies the environment credentials Terraform will use, rather than only the profile.

If credentials expire, repeat the login and export before retrying. Do not proceed if authentication fails.

## 3. Initialize the existing backend

For a checkout that is not already initialized with the existing backend, use the known bucket, key, and region:

```powershell
terraform "-chdir=terraform" init `
  "-backend-config=bucket=rbnlp-tfstate-423623828513" `
  "-backend-config=key=rbnlp/terraform.tfstate" `
  "-backend-config=region=eu-west-2"
```

Stop if initialization fails. Do not use `-migrate-state` or `-reconfigure` for a routine plan. If existing backend settings differ, investigate before proceeding; do not create or overwrite state to resolve the mismatch.

Use the same application variable values as the live environment and the intended change. In particular, if the backend uses non-default settings, `terraform_state_bucket_name` and `terraform_state_bucket_region` must match it. Set any other required overrides consistently with the deployment; do not assume Terraform remembers values passed to earlier plans.

## 4. Create and review a saved plan

Run the following from the repository root. PowerShell needs the complete `-chdir=...` and `-out=...` arguments quoted:

```powershell
terraform "-chdir=terraform" plan "-out=tfplan.manual"
```

The plan does not apply changes. If planning fails, stop: do not apply a plan file left by an earlier attempt. Review every proposed addition, update, replacement, and deletion, including any data-retention or IAM changes. Confirm the plan affects the intended account and resources.

To inspect the saved plan again:

```powershell
terraform "-chdir=terraform" show -no-color tfplan.manual
```

Stop if the plan includes unexpected changes or if approval is missing. A summary count alone is not enough to approve it.

## 5. Apply the reviewed plan

After review and approval, apply that exact saved plan:

```powershell
terraform "-chdir=terraform" apply "tfplan.manual"
```

Wait for `Apply complete!`. If the plan is stale, create and review a fresh one. If an apply fails or only partially succeeds, inspect the error and create a fresh plan before taking further action; do not blindly retry the saved plan.

## 6. Verify and clean up

Verify the changed AWS resources and, where relevant, ECS task health, ALB target health, and the HTTPS endpoints. Then run a fresh plan using the same intended variable values and investigate any unexpected differences:

```powershell
terraform "-chdir=terraform" plan
```

After the operation, remove the saved plan and session credentials:

```powershell
Remove-Item .\terraform\tfplan.manual
Remove-Item Env:AWS_ACCESS_KEY_ID, Env:AWS_SECRET_ACCESS_KEY, Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
Remove-Variable c, json -ErrorAction SilentlyContinue
```

Keep bootstrap state and the remote S3 state intact. The saved plan may also exist in other locations if you copied it; protect and remove those copies when no longer needed.
