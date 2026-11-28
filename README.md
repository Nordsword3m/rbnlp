# rbnlp

A German NLP API built with FastAPI and spaCy, providing tokenisation and part-of-speech tagging for German text.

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

All 17 tests should pass in ~5 seconds.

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

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/?s={text}` | Tokenise and tag a single German sentence |
| `POST` | `/` | Batch process multiple sentences — body: `{"s": ["text1", "text2"]}` |
| `GET` | `/health` | Health check — returns `{"status": "ok"}` |
| `GET` | `/data/v1.2.0/{file}.json` | Serve static German word data (v1.2.0) |
| `GET` | `/data/v1.2.1/{file}.json` | Serve static German word data (v1.2.1) |

### Example request

```bash
curl "http://localhost:8000/?s=Das%20ist%20ein%20Test."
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

### Data files

Each dataset version provides:

- `all.json` — full word list
- `0.json` … `N.json` — paginated sections of 1,000 entries each (last file contains the remainder)

| Version | Total entries | Last section file |
|---------|--------------|-------------------|
| v1.2.0  | 70,926       | `70.json` (926 entries) |
| v1.2.1  | 70,862       | `71.json` (33 entries) |

## Infrastructure

The infrastructure configuration and remote-state bootstrap are merged on `iac`. The state bucket has been bootstrapped and the application backend initialized. Existing ECS, ECR, and log-group resources were imported; the infrastructure and application are now running under Terraform. One task is healthy, and `/health`, the NLP endpoint, and `/data/v1.2.1/71.json` have been verified through the ALB. See [the infrastructure epic](https://github.com/Nordsword3m/rbnlp/issues/19) for progress.

The `terraform/` configuration defines a new VPC with public subnets, an internet-facing HTTP ALB, ECR, and an ECS Fargate service using FARGATE_SPOT. It does not create a NAT gateway. Tasks have public IPs, but accept inbound HTTP only from the ALB. The defaults use `eu-west-2`, the name `rbnlp`, and one task; see `terraform/variables.tf` for CIDRs, CPU, memory, image URI, and other overrides. FARGATE_SPOT capacity can be interrupted or unavailable.

The application log group retains logs indefinitely, which can incur ongoing storage costs. Terraform leaves the ECS cluster's Service Connect default namespace unmanaged so an existing setting is preserved; changes to that setting must be managed separately.

The Terraform workflow checks formatting, validates both configurations, and runs bootstrap tests; it does not plan or apply. Application image builds and deployments remain separate. The application infrastructure uses an S3 backend with versioning, encryption, and S3-native state locking (no DynamoDB table). The state bucket must be bootstrapped separately before initializing the application configuration. Bootstrap state itself remains local: protect it, retain a secure backup, and do not run bootstrap operations concurrently. Never commit state, plans, credentials, or sensitive values. The state bucket has Terraform deletion protection enabled.

The application deployment workflow uses GitHub Actions OIDC. It runs only from `main` after promotion, pushes both a commit-specific tag and `latest`, updates ECS, and waits for the service to stabilize. Before pushing, it verifies that the ECS task definition uses `latest`. The Terraform-managed AWS role is restricted to this repository's `main` branch and only the ECR push and ECS task-definition read and service actions needed by the workflow. The role and workflow changes require a reviewed Terraform apply and a repository variable before the workflow can deploy; Terraform infrastructure applies remain manual.

The currently running task definition uses a commit-specific image tag, whereas Terraform and the new deployment workflow use `latest`. Before enabling the workflow on `main`, retag the verified running image as `latest`, then review and apply a plan so Terraform's task definition also references `latest`:

```bash
ECR_URI=$(terraform -chdir=terraform output -raw ecr_repository_url)
TASK_DEFINITION=$(terraform -chdir=terraform output -raw task_definition_arn)
IMAGE=$(aws ecs describe-task-definition --task-definition "$TASK_DEFINITION" --region eu-west-2 --query 'taskDefinition.containerDefinitions[0].image' --output text)
IMAGE_TAG=${IMAGE##*:}
aws ecr get-login-password --region eu-west-2 | docker login --username AWS --password-stdin "${ECR_URI%%/*}"
docker pull "$ECR_URI:$IMAGE_TAG"
docker tag "$ECR_URI:$IMAGE_TAG" "$ECR_URI:latest"
docker push "$ECR_URI:latest"
terraform -chdir=terraform plan -var='desired_count=1' -out=tfplan
terraform -chdir=terraform show tfplan
```

After review and approval, apply that plan. Then apply the deployment-role Terraform changes separately after they are merged to `iac`, and set the repository Actions variable `AWS_DEPLOY_ROLE_ARN` to `terraform -chdir=terraform output -raw github_actions_deploy_role_arn`. Do not enable the `main` workflow until the role is applied, the variable is configured, and the task definition points at `latest`.

The bootstrap and deployment instructions below describe a fresh setup; do not repeat bootstrap or blindly reapply an old plan for an existing environment. Automatic Terraform apply, pull-request plan checks, and approval-gated infrastructure automation remain future work.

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

Confirm ECS task startup and CloudWatch logs, target-group health, and the ALB's `/health`, `/?s=...`, and data endpoints using the `load_balancer_dns_name` output. `GET /` without `s` returns HTTP 400, so `/health` is the health-check path.

Teardown and recreation still need to be documented and tested. An ECR repository containing images must be emptied before the application stack can be destroyed. The separately managed state bucket is protected from Terraform destruction and should be retained, along with bootstrap state, while the application stack is torn down and recreated.

ECR image expiration is disabled. The deployment workflow retains commit-specific tags for rollback and updates the mutable `latest` tag; retain rollback images until a safe image-retention policy is in place.
