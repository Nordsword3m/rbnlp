# rbnlp

A multilingual NLP API built with FastAPI and spaCy, providing tokenisation and part-of-speech tagging for German and Spanish text.

## Prerequisites

- Python 3.12
- Node.js v20+ *(only needed for Docker integration tests)*
- Docker *(only needed for container build/test)*
- Terraform 1.10 or later *(only needed for infrastructure)*

## Installation

Install the Python dependencies before running the API or its tests:

```bash
pip install -r requirements.txt
```

> This downloads ~420 MB including PyTorch, spaCy, and the German language model. Expect ~2 minutes on first run.

## Running Tests

```
cd src
python -m pytest -vv
```

All tests should pass in ~5 seconds. The test suite includes coverage for both German and Spanish language processing.

## Running the Development Server

```
cd src
python -m fastapi dev main.py --port 8000
```

The API will be available at <http://127.0.0.1:8000>.  
Interactive API docs (Swagger UI) are at <http://127.0.0.1:8000/docs>.

## Running the Production Server

```
cd src
python -m fastapi run main.py --port 8080
```

## Docker

### Build the image

The Docker build context excludes `terraform/`, including local state and provider files.

```bash
docker build -t rbnlp .
```

### Run the container

```bash
docker run -d -p 5000:80 rbnlp
```

### Run integration tests against the container

```bash
node testContainer.js http://localhost:5000
```

The container integration test runs on pull requests targeting `main` and on
pushes to `main`. Deployment runs only on `main`, after the test succeeds.

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/{lang}?s={text}` | Tokenise and tag a single sentence (German: `de`, Spanish: `es`) |
| `POST` | `/{lang}` | Batch process multiple sentences — body: `{"s": ["text1", "text2"]}` |
| `GET` | `/health` | Health check — returns `{"status": "ok"}` |
| `GET` | `/data/v1.2.0/{file}.json` | Serve static German word data (v1.2.0) |
| `GET` | `/data/v1.2.1/{file}.json` | Serve static German word data (v1.2.1) |
| `GET` | `/data/v1.3.0/de/{file}.json` | Serve static German word data (v1.3.0) |

### Example requests

**German:**
```bash
curl "http://localhost:8000/de?s=Das%20ist%20ein%20Test."
```

```json
[
  {"text": "Das", "tag": "PDS", "case": "Nom"},
  {"text": "ist", "tag": "VAFIN", "case": ""},
  {"text": "ein", "tag": "ART", "case": "Nom"},
  {"text": "Test", "tag": "NN", "case": "Nom"},
  {"text": ".", "tag": "$.", "case": ""}
]
```

**Spanish:**
```bash
curl "http://localhost:8000/es?s=Esto%20es%20una%20prueba."
```

```json
[
  {"text": "Esto", "tag": "PD", "case": "Nom"},
  {"text": "es", "tag": "V", "case": ""},
  {"text": "una", "tag": "ART", "case": "Nom"},
  {"text": "prueba", "tag": "NN", "case": "Nom"},
  {"text": ".", "tag": "PUNCT", "case": ""}
]
```

### Data files

Each dataset version provides:

- `all.json` — full word list
- `0.json` … `N.json` — paginated sections of 1,000 entries each (last file contains the remainder)

| Version | Language | Total entries | Last section file |
|---------|----------|--------------|-------------------|
| v1.2.0  | German   | 70,926       | `70.json` (926 entries) |
| v1.2.1  | German   | 70,862       | `71.json` (33 entries) |
| v1.3.0  | German   | 70,862       | `71.json` (33 entries) |

**Note:** v1.3.0 German data is accessible at `/data/v1.3.0/de/{file}.json`.

## Infrastructure

The infrastructure configuration and remote-state bootstrap are merged on `main`. The state bucket has been bootstrapped and the application backend initialized. Existing resources were imported, then the application stack was fully torn down and recreated from Terraform on 2026-12-02; the protected state bucket and hosted zone were retained. One task is healthy, and the HTTPS endpoints and a Terraform no-change plan were verified after recreation. See [the infrastructure epic](https://github.com/Nordsword3m/rbnlp/issues/19) and the [bootstrap, teardown, and recreation guide](docs/terraform-bootstrap-and-teardown.md).

For a manual workstation-based plan and apply, including AWS login, see the [manual Terraform plan and apply guide](docs/terraform-manual-plan-and-apply.md).

The `terraform/` configuration defines a VPC with public subnets, an internet-facing ALB, ECR, and an ECS Fargate service using FARGATE_SPOT. The verified public URL is `https://redenbot.com`: TLS terminates at the ALB, HTTP redirects to HTTPS, and the ALB forwards HTTP to the container on port 80. The public Route 53 hosted zone must already exist in the same AWS account and be authoritative for `redenbot.com`. It does not create a NAT gateway. Tasks have public IPs, but accept inbound HTTP only from the ALB. The defaults use `eu-west-2`, the name `rbnlp`, and one task with 0.25 vCPU and 1 GiB memory; see `terraform/variables.tf` for CIDRs, CPU, memory, image URI, and other overrides. `TF_VAR_task_cpu` and `TF_VAR_task_memory` overrides take precedence over the defaults. Changes require a reviewed apply. FARGATE_SPOT capacity can be interrupted or unavailable.

### HTTPS and DNS cutover

The HTTPS configuration requests a regional ACM certificate, creates its Route 53 DNS validation record, and waits for issuance before creating the HTTPS listener. It then points the `redenbot.com` A record at the ALB and redirects port 80 to HTTPS. The ALB's AWS hostname is not covered by the certificate; use `redenbot.com` for HTTPS.

For a new environment or DNS cutover, inspect the public hosted zone, confirm domain delegation, and review existing A, AAAA, and ACM validation records. The apex DNS change sends existing `redenbot.com` traffic to this API; stale AAAA records can send IPv6 clients elsewhere. Terraform does not overwrite existing records by default. If an A record already exists, agree on the cutover and import it into `aws_route53_record.application` before planning; resolve any pre-existing validation record or conflicting AAAA record deliberately. Review the saved plan for all DNS changes before applying, and account for DNS propagation and certificate issuance time. Keep the ACM validation record for automatic renewal.

The HTTPS cutover was applied and verified on 2026-12-02: `https://redenbot.com/health`, the NLP endpoint, and `/data/v1.2.1/71.json` returned HTTP 200, and HTTP redirected to HTTPS. For future changes, verify the certificate, target health, these endpoints, and the redirect after applying.

Terraform configures 30 days of application logs by default (`log_retention_in_days`) and retains the 10 most recent tagged ECR images by default (`ecr_image_retention_count`), protects `latest` separately, and expires untagged intermediate images after one day. The image count must be at least three, preserving two distinct backups in addition to the current image when available. These settings require a reviewed manual apply; verify the live configuration before relying on them. Terraform leaves the ECS cluster's Service Connect default namespace unmanaged so an existing setting is preserved; changes to that setting must be managed separately. See [the AWS cost assessment](docs/aws-cost-assessment.md) for the baseline, remaining proposals, and rollback/data-retention review.

The Terraform validation workflow checks formatting, validates both configurations, and runs bootstrap tests. Pull requests receive offline validation only, not an AWS-backed plan. An AWS-backed validation plan can be started manually from `main` with `workflow_dispatch` when the required repository variables are configured; it plans the trusted `main` commit, not PR changes. Review infrastructure changes and plans before applying them. The validation workflow does not upload plan artifacts; the separate approval-gated apply workflow temporarily stores a plan as described below. Application image builds and deployments remain separate. The application infrastructure uses an S3 backend with versioning, encryption, and S3-native state locking (no DynamoDB table). Bootstrap state itself remains local: protect it, retain a secure backup, and do not run bootstrap operations concurrently. Never commit state, plans, credentials, or sensitive values. The state bucket has Terraform deletion protection enabled.

The Terraform-managed plan role trusts this repository's `main` branch identity, including any workflow running on `main`; protect that branch and review workflow changes. It can read the application state and AWS infrastructure, but the state object is read-only. It can create, update, and delete the adjacent `.tflock` object as needed for locking and lock cleanup; it cannot apply infrastructure changes. The role has been applied and the repository variables are configured. For a new environment, obtain the values from these Terraform outputs:

```bash
terraform -chdir=terraform output -raw github_actions_plan_role_arn
terraform -chdir=terraform output -raw terraform_state_backend_bucket_name
terraform -chdir=terraform output -raw terraform_state_backend_region
```

- `AWS_TERRAFORM_PLAN_ROLE_ARN`: role ARN from `github_actions_plan_role_arn`
- `AWS_TERRAFORM_STATE_BUCKET`: backend bucket from `terraform_state_backend_bucket_name`
- `AWS_TERRAFORM_STATE_REGION`: backend region from `terraform_state_backend_region`

If any of these variables are missing, the AWS-backed plan job is skipped while offline checks continue. The configured AWS-backed plan workflow completed successfully on `main` on 2026-12-02.

The application variables `terraform_state_bucket_name` and `terraform_state_bucket_region` must match the actual backend. Their defaults match the bootstrap defaults (`rbnlp-tfstate-<account_id>` and `eu-west-2`), independently of the application name and region. If bootstrap used overrides, set both application variables to the bootstrap outputs for every local plan and apply, including the plan that creates the role. The workflow supplies them from the repository variables above; update the variables and role together if the backend changes.

### Approval-gated infrastructure apply

The `Apply Terraform` workflow is manual-dispatch only and runs only from `main`. First apply the Terraform changes from a trusted workstation to create the separate apply role, then configure the GitHub Actions environment named `terraform-apply`: restrict deployments to `main` and require approval from designated reviewers. Add the repository variable `AWS_TERRAFORM_APPLY_ROLE_ARN` using `terraform -chdir=terraform output -raw github_actions_apply_role_arn`; the environment approval is required before the workflow can assume this role. The role trusts only the `terraform-apply` environment OIDC subject, can update the application infrastructure and its execution/deploy/plan roles, and can write the application state and lock objects. It cannot modify its own trust or policy and cannot write the separately protected bootstrap state bucket.

DNS changes are limited to the apex A record and underscore-prefixed CNAME records under `redenbot.com` for ACM validation. The latter wildcard also permits other matching CNAMEs because ACM generates the validation name.

ECS does not support resource-level permissions for `DeregisterTaskDefinition`, so the apply role can deregister any task definition in the configured region, not just the application family.

If the live stack was created with non-default Terraform inputs, set matching optional repository variables `TF_VAR_name`, `TF_VAR_region`, `TF_VAR_vpc_cidr`, `TF_VAR_public_subnet_cidrs` (HCL list syntax), `TF_VAR_container_image`, `TF_VAR_task_cpu`, `TF_VAR_task_memory`, `TF_VAR_desired_count`, `TF_VAR_log_retention_in_days` and `TF_VAR_ecr_image_retention_count`; the workflow passes any that are set to Terraform and otherwise uses the defaults.

To run, manually dispatch `Apply Terraform` from `main` and choose `apply`. The plan job uses the read-only plan role and displays the full plan in the workflow run's **Summary**. Review the commit and plan, then approve the `terraform-apply` environment to apply that exact saved plan. The binary plan is stored as a GitHub Actions artifact for one day; it can contain sensitive state and is accessible to users with repository Actions access. The summary and logs may also reveal values not marked sensitive, so protect access to them. If the artifact expires, verification fails, or Terraform reports the plan is stale, dispatch a new run and review its new plan; no replacement plan is silently applied. Plans over the Actions summary size limit fail before approval. Choosing `do-not-apply` performs no infrastructure operation. Infrastructure changes can affect the live API.

The workflow rejects plans that change its own apply role or inline policy: those changes require a trusted workstation with separate permissions. The 2026-12-05 apply failed because the live apply role could not deregister the existing task definition during replacement. Do not retry its saved plan. After merging this policy fix, from a trusted workstation, initialize the same backend with the same Terraform variable values as the workflow and use an authorized AWS identity. Create and review a targeted plan to update the apply role and policy (including any dependencies), then apply that exact plan:

```bash
terraform -chdir=terraform plan -input=false -lock-timeout=5m \
  -target=aws_iam_role.github_actions_apply \
  -target=aws_iam_role_policy.github_actions_apply -out=tfplan
terraform -chdir=terraform show -no-color tfplan
terraform -chdir=terraform apply -input=false -lock-timeout=5m tfplan
```

Protect and remove the local plan file afterward; it may contain sensitive state. Targeting is only for this bootstrap/recovery step and may include dependencies. Then dispatch a new workflow run and review the full fresh plan before approving it.

On 2026-12-02, the plan-review and approval flow completed successfully: the downloaded plan passed checksum verification and the approved apply reported no infrastructure changes. The application stack was subsequently destroyed and recreated successfully from reviewed Terraform plans; bootstrap-state backup remains outstanding.

The application deployment workflow uses GitHub Actions OIDC. It runs only from `main`, pushes both a commit-specific tag and `latest`, updates ECS, and waits for the service to stabilize. Before pushing, it verifies that the ECS task definition uses `latest`. The Terraform-managed AWS role is restricted to this repository's `main` branch and only the ECR push and ECS task-definition read and service actions needed by the workflow. The role and workflow are applied, `AWS_DEPLOY_ROLE_ARN` is configured, and the first automated deployment succeeded. Terraform infrastructure applies remain manual.

The ECS task definition uses the `latest` image tag. The application deployment role is managed by Terraform, and the `AWS_DEPLOY_ROLE_ARN` repository variable is required by the main-branch application workflow; it is currently configured.

The bootstrap and deployment instructions below describe a fresh setup; do not repeat bootstrap or blindly reapply an old plan for an existing environment. Terraform plan checks do not apply changes. Infrastructure applies require manual action, either from a trusted workstation or through the approval-gated workflow above once configured.

### Bootstrap the Terraform backend

Run this once with AWS credentials that can create and configure S3 buckets. First verify the AWS account and region, then create and inspect the saved plan:

```bash
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap fmt -check
terraform -chdir=terraform/bootstrap validate
terraform -chdir=terraform/bootstrap test
terraform -chdir=terraform/bootstrap plan -out=tfplan
terraform -chdir=terraform/bootstrap show tfplan
```

Only after reviewing and approving the plan:

```bash
terraform -chdir=terraform/bootstrap apply tfplan
```

Configure the main Terraform workspace to use the created backend. Use Terraform 1.10 or later for every operation against this state; older versions cannot honor the S3 lock. The backend identity needs `s3:ListBucket` on the bucket, `s3:GetObject` and `s3:PutObject` on the state object, and `s3:GetObject`, `s3:PutObject`, and `s3:DeleteObject` on the adjacent `.tflock` object. Keep the same backend settings for later `init` commands; `-migrate-state` copies any existing local state to S3:

```bash
STATE_BUCKET=$(terraform -chdir=terraform/bootstrap output -raw state_bucket_name)
STATE_REGION=$(terraform -chdir=terraform/bootstrap output -raw state_region)
export TF_VAR_terraform_state_bucket_name="$STATE_BUCKET"
export TF_VAR_terraform_state_bucket_region="$STATE_REGION"
terraform -chdir=terraform init \
  -backend-config="bucket=$STATE_BUCKET" \
  -backend-config="key=rbnlp/terraform.tfstate" \
  -backend-config="region=$STATE_REGION" \
  -migrate-state
```

For a fresh repository, the default image (`<created ECR URI>:latest`) does not exist yet. First create and inspect an infrastructure plan with zero tasks:

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform validate
terraform -chdir=terraform plan -var='desired_count=0' -out=tfplan
terraform -chdir=terraform show tfplan
```

After review and approval, apply that plan and build and push the application image separately:

```bash
terraform -chdir=terraform apply tfplan

ECR_URI=$(terraform -chdir=terraform output -raw ecr_repository_url)
IMAGE_TAG=$(git rev-parse HEAD)
aws ecr get-login-password --region eu-west-2 | docker login --username AWS --password-stdin "${ECR_URI%%/*}"
docker build --platform linux/amd64 -t "$ECR_URI:latest" -t "$ECR_URI:$IMAGE_TAG" .
docker push "$ECR_URI:$IMAGE_TAG"
docker push "$ECR_URI:latest"

terraform -chdir=terraform plan -out=tfplan
terraform -chdir=terraform show tfplan
```

After reviewing and approving the task-start plan:

```bash
terraform -chdir=terraform apply tfplan
```

Use the same variable overrides on both plans, except for `desired_count`, which starts at zero and should be set to the intended task count in the second plan. If overriding `region`, use that region for the ECR login too. Alternatively, specify an existing accessible image via `container_image`.

Confirm ECS task startup and CloudWatch logs, target-group health, and `/health`, `/?s=...`, and data endpoints through `https://redenbot.com`. `GET /` without `s` returns HTTP 400, so `/health` is the health-check path.

For teardown and recreation, follow the [bootstrap, teardown, and recreation guide](docs/terraform-bootstrap-and-teardown.md). It documents the reviewed destroy/recreate sequence and the ECR cleanup requirement. Retain the separately managed state bucket and hosted zone. Bootstrap-state backup remains outstanding; never destroy the protected state bucket as part of application-stack teardown.

The deployment workflow pushes commit-specific tags and updates the mutable `latest` tag. The proposed ECR lifecycle policy retains the 10 newest tagged images by default, protects `latest` separately, and expires untagged intermediates after one day. Review and approve log or rollback-retention changes before applying them.
