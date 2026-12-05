# Terraform bootstrap, teardown, and recreation

This guide covers the separately managed Terraform state-bucket bootstrap and application stack in `terraform/`. The teardown and recreation procedure was verified on 2026-12-02. Commands are written for Windows PowerShell, AWS CLI profile `rbnlp`, and `eu-west-2`.

## Safeguards

- The application stack uses an S3 backend. Never destroy the state bucket or remove the remote application state during application teardown. The bucket is managed separately by `terraform/bootstrap/` and has deletion protection. The Route 53 hosted zone is a data source and must remain.
- Teardown takes `redenbot.com` offline, removes its DNS records and certificate, and deletes the CloudWatch log group and all its logs. Export logs first if they must be retained.
- ECR must be empty before Terraform can delete its repository. Deleting images is permanent and removes commit-tagged rollback images too. Confirm that all images may be discarded before deleting them.
- Teardown removes the GitHub OIDC provider and plan, apply, and deployment IAM roles. GitHub workflows cannot access AWS until these are recreated and their configuration is verified.
- Saved plans can contain sensitive state and configuration. Keep them local, never commit or upload them, and remove them after use. Do not share credentials, state, or unredacted plan contents.
- Review every plan and apply only the exact saved plan you approved. Do not use `-auto-approve`.
- Use a least-privileged AWS identity with the required permissions. Avoid using the account root user for routine Terraform operations.

## AWS credentials in PowerShell

Sign in to the existing profile and verify the identity before changing infrastructure. When Terraform cannot read the AWS CLI profile directly, export temporary credentials into the current PowerShell session. Do not print or share the credential object. See the [manual plan and apply guide](terraform-manual-plan-and-apply.md) for a complete authentication and review procedure.

```powershell
aws login --profile rbnlp
aws sts get-caller-identity --profile rbnlp

$json = aws configure export-credentials --profile rbnlp --format process
if ($LASTEXITCODE -ne 0) { throw "Credential export failed; sign in to the AWS profile again." }
$c = $json | ConvertFrom-Json
if (-not $c.AccessKeyId -or -not $c.SecretAccessKey) { throw "Credential export returned incomplete credentials." }
$env:AWS_ACCESS_KEY_ID = $c.AccessKeyId
$env:AWS_SECRET_ACCESS_KEY = $c.SecretAccessKey
Remove-Item Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
if ($c.SessionToken) { $env:AWS_SESSION_TOKEN = $c.SessionToken }
$env:AWS_REGION = "eu-west-2"
```

These are temporary variables for the current shell. Refresh them if STS reports an expired token, and clear them when finished:

```powershell
Remove-Item Env:AWS_ACCESS_KEY_ID, Env:AWS_SECRET_ACCESS_KEY, Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
```

## Bootstrap the state bucket (new environment only)

Do not repeat this section for an existing environment or an already-created backend. Verify the AWS identity, inspect the bootstrap configuration, and review its plan:

```powershell
terraform "-chdir=terraform/bootstrap" init
terraform "-chdir=terraform/bootstrap" fmt -check
terraform "-chdir=terraform/bootstrap" validate
terraform "-chdir=terraform/bootstrap" test
terraform "-chdir=terraform/bootstrap" plan "-out=tfplan"
terraform "-chdir=terraform/bootstrap" show -no-color tfplan
```

Only after verifying the intended encrypted, versioned bucket with public access blocked and deletion protection enabled, apply the saved plan:

```powershell
terraform "-chdir=terraform/bootstrap" apply "tfplan"
```

Bootstrap state is local at `terraform/bootstrap/terraform.tfstate`. Protect it, keep a secure backup, and never commit or share it. The backup is a separate responsibility from remote application state. Do not run concurrent bootstrap operations.

Initialize the application Terraform backend using the bucket and region produced by bootstrap. Keep the same backend settings for later initializations. Use Terraform 1.10 or later for S3-native lockfiles:

```powershell
$bucket = (terraform "-chdir=terraform/bootstrap" output -raw state_bucket_name).Trim()
$region = (terraform "-chdir=terraform/bootstrap" output -raw state_region).Trim()
terraform "-chdir=terraform" init `
  "-backend-config=bucket=$bucket" `
  "-backend-config=key=rbnlp/terraform.tfstate" `
  "-backend-config=region=$region"
```

Add `-migrate-state` only when intentionally migrating existing local application state to the remote backend. Never replace existing remote state without a reviewed recovery plan.

## Tear down the application stack

Confirm the outage window and whether logs and images may be permanently deleted. Export any logs that must be retained. Verify the AWS identity and confirm that the state bucket and hosted zone are not targets.

Terraform cannot delete a non-empty ECR repository. Only if all images, including rollback images, have been approved for deletion, list and delete them. The delete response must have no failures, and the final list must be empty:

```powershell
aws ecr list-images --repository-name rbnlp --region eu-west-2 --profile rbnlp --query "imageIds[*]" --output json |
  Out-File -Encoding ascii ids.json
aws ecr batch-delete-image --repository-name rbnlp --region eu-west-2 --profile rbnlp --image-ids file://ids.json
Remove-Item .\ids.json
aws ecr list-images --repository-name rbnlp --region eu-west-2 --profile rbnlp --query "imageIds[*]" --output json
```

Create and inspect a saved destroy plan from the repository root. In PowerShell, quote `-chdir` and each `-option=value` argument:

```powershell
terraform "-chdir=terraform" plan -destroy "-out=tfplan.destroy"
terraform "-chdir=terraform" show -no-color tfplan.destroy
```

Confirm that the plan includes only the expected application resources and does not include the state bucket or Route 53 hosted zone. The verified 2026-12-02 plan showed `0 to add, 0 to change, 32 to destroy`.

After review and explicit approval, apply that exact plan:

```powershell
terraform "-chdir=terraform" apply "tfplan.destroy"
```

Wait for `Destroy complete!` and investigate any errors. The verified teardown destroyed all 32 application resources while retaining the remote state bucket and hosted zone. It permanently removed the ECR images and CloudWatch logs. Remove the saved plan after completion:

```powershell
Remove-Item .\terraform\tfplan.destroy
```

## Recreate the application stack

The configured ECS image does not exist until it has been pushed. First recreate infrastructure with zero tasks. Review the saved plan; it should show only intended creations and no destroys. The verified plan showed `32 to add, 0 to change, 0 to destroy`.

```powershell
terraform "-chdir=terraform" plan "-var=desired_count=0" "-out=tfplan.zero"
terraform "-chdir=terraform" show -no-color tfplan.zero
terraform "-chdir=terraform" apply "tfplan.zero"
```

Build and push the image from the repository root. This pushes both `latest` and the current commit tag:

```powershell
$ecr = (terraform "-chdir=terraform" output -raw ecr_repository_url).Trim()
$registry = $ecr.Split('/')[0]
$tag = (git rev-parse HEAD).Trim()
aws ecr get-login-password --region eu-west-2 --profile rbnlp |
  docker login --username AWS --password-stdin $registry
docker build --platform linux/amd64 -t "${ecr}:latest" -t "${ecr}:$tag" .
docker push "${ecr}:$tag"
docker push "${ecr}:latest"
```

Do not use the **Build and deploy to ECS** workflow as an image-push-only step when desired task count is zero. In the verified recreation, the image push succeeded but the workflow's stability check failed while the zero-task ECS deployment was still `IN_PROGRESS`. ECS later completed that deployment after the desired count was raised to one. Once tasks are running, the normal workflow can be used.

Plan and review the task-count change; investigate any additional changes before applying:

```powershell
terraform "-chdir=terraform" plan "-var=desired_count=1" "-out=tfplan.start"
terraform "-chdir=terraform" show -no-color tfplan.start
terraform "-chdir=terraform" apply "tfplan.start"
```

The expected change is `aws_ecs_service.main` from `desired_count = 0` to `1`. Verify ECS has one running task and a completed deployment, then check target health:

```powershell
aws ecs describe-services --cluster rbnlp-cluster --services rbnlp-service --region eu-west-2 --profile rbnlp --query "services[0].{desired:desiredCount,running:runningCount,pending:pendingCount,deployments:deployments}" --output json
aws elbv2 describe-target-health --target-group-arn (terraform "-chdir=terraform" output -raw target_group) --region eu-west-2 --profile rbnlp
```

Verify the public service:

```powershell
curl.exe -sS -o NUL -w "health: %{http_code}`n" https://redenbot.com/health
curl.exe -sS -o NUL -w "NLP: %{http_code}`n" "https://redenbot.com/?s=Hallo"
curl.exe -sS -o NUL -w "data: %{http_code}`n" https://redenbot.com/data/v1.2.1/71.json
curl.exe -sS -o NUL -w "HTTP: %{http_code} -> %{redirect_url}`n" http://redenbot.com/health
```

Expected results: one running task, a healthy target, HTTP 200 for health/NLP/data, and an HTTP-to-HTTPS redirect. Finish with a normal Terraform plan and confirm it reports no changes. The verified recreation on 2026-12-02 met these checks.
