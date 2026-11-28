# rbnlp

A German NLP API built with FastAPI and spaCy, providing tokenisation and part-of-speech tagging for German text.

## Prerequisites

- Python 3.12
- Node.js v20+ *(only needed for Docker integration tests)*
- Docker *(only needed for container build/test)*
- Terraform 1.10 or later *(only needed for infrastructure)*

## Installation

Install all Python dependencies (required before any other step):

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

```bash
docker build -t rbnlp .
```

### Run the container

```bash
docker run -d -p 5000:5000 rbnlp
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

The `terraform/` configuration creates a new VPC with public subnets, an internet-facing HTTP ALB, ECR, and an ECS Fargate service using FARGATE_SPOT. It does not create a NAT gateway. Tasks have public IPs, but accept inbound HTTP only from the ALB. The defaults use `eu-west-2`, the name `rbnlp`, and one task; see `terraform/variables.tf` for CIDRs, CPU, memory, image URI, and other overrides. FARGATE_SPOT capacity can be interrupted or unavailable.

The infrastructure workflow only formats and validates; it does not apply changes. Application image builds and deployments remain separate. The application infrastructure uses an S3 backend with versioning, encryption, and S3-native state locking. The state bucket must be bootstrapped separately before initializing the application configuration. Bootstrap state itself remains local, so protect and retain that state file and never commit it. The state bucket has Terraform deletion protection enabled.

### Bootstrap the Terraform backend

Run this once with AWS credentials that can create and configure S3 buckets. Review the saved plan before applying it:

```bash
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap fmt -check
terraform -chdir=terraform/bootstrap validate
terraform -chdir=terraform/bootstrap plan -out=tfplan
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

For a fresh repository, the default image (`<created ECR URI>:latest`) does not exist yet. With AWS credentials configured, first review and apply a plan with zero tasks, then build and push the application image separately:

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform validate
terraform -chdir=terraform plan -var='desired_count=0' -out=tfplan
terraform -chdir=terraform apply tfplan

ECR_URI=$(terraform -chdir=terraform output -raw ecr_repository_url)
IMAGE_TAG=$(git rev-parse HEAD)
aws ecr get-login-password --region eu-west-2 | docker login --username AWS --password-stdin "${ECR_URI%%/*}"
docker build --platform linux/amd64 -t "$ECR_URI:latest" -t "$ECR_URI:$IMAGE_TAG" .
docker push "$ECR_URI:$IMAGE_TAG"
docker push "$ECR_URI:latest"

terraform -chdir=terraform plan -out=tfplan
terraform -chdir=terraform apply tfplan
```

Use the same variable overrides on both plans, including `desired_count` if a value other than the default is wanted. If overriding `region`, use that region for the ECR login too. Alternatively, specify an existing accessible image via `container_image`. Review every plan before applying and verify `/health` through the `load_balancer_dns_name` output. An ECR repository containing images must be emptied before Terraform can destroy it.

ECR image expiration is disabled because the deployment workflow only pushes `latest`. Retain deployed and rollback images, including untagged images, until a safe image-retention policy is in place.
