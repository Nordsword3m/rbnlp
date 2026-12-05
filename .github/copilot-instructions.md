# Copilot Instructions for rbnlp

## Repository Overview

**rbnlp** is a multilingual NLP API service built with FastAPI and spaCy. It provides tokenization and part-of-speech tagging for German and Spanish text using spaCy's `de_core_news_md` and `es_core_news_md` models. The service is containerized with Docker and deployed to AWS ECS through Terraform.

**Repository Size**: ~250MB (includes 180MB+ of static JSON data files)
**Primary Language**: Python 3.12
**Framework**: FastAPI 0.115.2
**NLP Library**: spaCy 3.8.2 with de_core_news_md (German) and es_core_news_md (Spanish) models

## Project Structure

```
rbnlp/
├── .github/
│   ├── copilot-instructions.md    # This file
│   └── workflows/
│       ├── test-and-deploy.yml    # Container tests on PRs and main; deployment on main
│       ├── test-api.yml           # Test workflow (runs on all branches)
│       └── terraform-validate.yml # Terraform format, validation, and bootstrap tests
├── src/
│   ├── main.py                    # FastAPI application (~60 lines)
│   ├── test_main.py               # Pytest test suite (parametrized test cases covering German and Spanish)
│   └── data/
│       ├── v1.2.0/                # Static JSON data files (70,926 German word entries)
│       │   ├── all.json           # Full dataset (70,926 entries)
│       │   └── 0.json through 70.json  # Paginated data
│       ├── v1.2.1/                # Versioned German dataset (70,862 entries)
│       └── v1.3.0/                # Latest versioned dataset with language subdirectories
│           └── de/                # German data (70,862 entries)
├── German-Words/                  # Git submodule (currently empty in working directory)
├── Dockerfile                     # Container definition (runs on port 80)
├── terraform/                     # Terraform IaC for ECS/ALB infrastructure
│   └── bootstrap/                 # Separate S3 state bucket configuration and tests
├── docs/                           # Operational guides
├── requirements.txt               # Python dependencies (75 packages)
├── testContainer.js               # Node.js integration tests for deployed container
└── .gitignore                     # Excludes env/, __pycache__/

```

## Build and Test Instructions

### Prerequisites

- **Python**: 3.12 (verified with 3.12.3)
- **Node.js**: v20+ (for integration tests, verified with v20.19.6)
- **Docker**: Latest version (verified with 28.0.4)
- **Terraform**: 1.10 or later for infrastructure work

### Installation

Install dependencies before running the API or its tests:

```bash
pip install -r requirements.txt
```

**Installation time**: ~2 minutes (downloads ~420MB including PyTorch 2.5.1, spaCy models for German and Spanish, and CUDA libraries)
**Critical dependencies**: spaCy, FastAPI, PyTorch, de_core_news_md (German language model), es_core_news_md (Spanish language model)

**Note**: requirements.txt is UTF-16 encoded, but pip handles this correctly. If you encounter encoding issues, convert to UTF-8: `iconv -f UTF-16 -t UTF-8 requirements.txt > requirements_utf8.txt`

### Running Tests

**Command**: 
```bash
cd src && python -m pytest -vv
```

**Test execution time**: ~5 seconds
**Expected result**: All parametrized test cases pass (German and Spanish language tests)
**Test coverage**:
- GET endpoint with language parameter and query string
- POST endpoint with language parameter and body data (single and batch)
- Static file serving for data endpoints (v1.2.0, v1.2.1, v1.3.0)
- Multilingual support for both German (de) and Spanish (es)
- Error handling (400, 404, 422 status codes)
- Health check endpoint

**Note**: Tests must be run from the `src/` directory as they use relative imports and file paths.

### Running the Development Server

**Command**:
```bash
cd src && fastapi dev main.py --port 8000
```

**Access**: http://127.0.0.1:8000
**API docs**: http://127.0.0.1:8000/docs (automatic OpenAPI documentation)

### Running the Production Server

**Command**:
```bash
cd src && fastapi run main.py --port 8080
```

**Note**: Port 80 requires root privileges. Use port 8080 for local testing.

### Building the Docker Container

**Command**:
```bash
docker build -t rbnlp .
```

**Build context**: Uses Python 3.12 base image, installs AWS CLI and all dependencies
**Working directory**: Container sets `/app` as workdir and copies `src/` contents there

### Testing the Docker Container

**Command**:
```bash
docker run -d -p 5000:80 rbnlp
node testContainer.js http://localhost:5000
```

The container listens internally on **port 80** (required for AWS ECS). The `-p 5000:80` flag maps host port 5000 to the container's port 80 for local testing convenience.

## API Endpoints

1. **GET /{lang}?s={text}** - Tokenize and tag a single sentence (German: `de`, Spanish: `es`)
2. **POST /{lang}** with `{"s": ["text1", "text2", ...]}` - Batch process multiple sentences
3. **GET /health** - Health check endpoint (returns `{"status": "ok"}`)
4. **GET /data/v1.2.0/{file}.json** - Serve static German word data files (v1.2.0)
5. **GET /data/v1.2.1/{file}.json** - Serve static German word data files (v1.2.1)
6. **GET /data/v1.3.0/de/{file}.json** - Serve static German word data files (v1.3.0)

**Language Support**:
- **German** (`de`): Uses `de_core_news_md` spaCy model, supports POS tags (PDS, VAFIN, ART, NN, etc.)
- **Spanish** (`es`): Uses `es_core_news_md` spaCy model, supports POS tags (PD, V, ART, NN, PRON, PUNCT, etc.)

**Note**: JSON files are formatted with pretty-printing, so line counts are much higher than entry counts. All endpoints with unsupported languages return HTTP 400 with error details.

## GitHub Workflows

### test-api.yml (Runs on All Branches)

**Trigger**: Push to any branch, manual workflow dispatch
**Steps**:
1. Checkout with submodules (`submodules: recursive`)
2. Set up Python 3.12
3. Install dependencies: `pip install -r requirements.txt`
4. Run tests: `cd src && python -m pytest -vv`

**Expected duration**: ~3 minutes

### test-and-deploy.yml (Container Tests on PRs and Main)

**Trigger**: Pull requests targeting main, push to main, manual workflow dispatch
**Steps**:

**Job 1: test-container**
1. Checkout with submodules
2. Set up Docker buildx
3. Build Docker image
4. Run container with `-p 5000:80` (host port 5000 → container port 80)
5. Run Node.js integration tests

**Job 2: build-and-deploy** (main only; requires test-container success)
1. Checkout with submodules
2. Authenticate with AWS through OIDC using the Terraform-managed deploy role
3. Login to Amazon ECR
4. Build and push a commit-specific tag and `latest`
5. Force a new ECS deployment and wait for the service to stabilize

**Environment variables**:
- `ECR_IMAGE`: rbnlp
- `ECS_CLUSTER`: rbnlp-cluster
- `ECS_SERVICE`: rbnlp-service
- `AWS_REGION`: eu-west-2

**Required repository variable**: `AWS_DEPLOY_ROLE_ARN`, set from the Terraform output after the role has been applied. The role trust is restricted to `repo:Nordsword3m/rbnlp:ref:refs/heads/main`; its permissions are limited to pushing to the rbnlp ECR repository and updating/describing the rbnlp ECS service. Do not add long-lived AWS access keys.

### Terraform plan role

The configured `AWS_TERRAFORM_PLAN_ROLE_ARN` repository variable enables AWS-backed manual plans from `main` only, not PR code. The role trusts any workflow on this repository's `main` branch, so protect that branch and review workflow changes. The role can read Terraform state and infrastructure, but the state object is read-only. It can create, update, and delete the adjacent `.tflock` object as needed for locking and lock cleanup; it cannot apply changes. All PRs receive offline validation only. The validation workflow does not upload plan files; the separate apply workflow temporarily stores a sensitive plan artifact for approval as described below. The AWS-backed manual plan completed successfully after the role and backend variables were configured; infrastructure applies remain manual:

- `AWS_TERRAFORM_PLAN_ROLE_ARN` from `terraform -chdir=terraform output -raw github_actions_plan_role_arn`
- `AWS_TERRAFORM_STATE_BUCKET` from `terraform -chdir=terraform output -raw terraform_state_backend_bucket_name`
- `AWS_TERRAFORM_STATE_REGION` from `terraform -chdir=terraform output -raw terraform_state_backend_region`

If any required repository variables are missing, AWS-backed plans are skipped. Set the application Terraform variables `terraform_state_bucket_name` and `terraform_state_bucket_region` to the actual bootstrap outputs for local plans and applies when using non-default backend settings.

### terraform-validate.yml (Runs on Terraform Changes)

**Trigger**: Push/PR changes touching `terraform/**`, manual workflow dispatch
**Steps**:
1. Checkout repository
2. Set up Terraform 1.10
3. Run `terraform fmt -check -recursive`
4. Initialize without a backend, validate, and run tests for the application infrastructure configuration
5. Initialize without a backend, validate, and run `terraform test` in `terraform/bootstrap`

**Purpose**: Run formatting, validation, and bootstrap tests. A separate job creates an AWS-backed plan only for manual dispatches from `main` once plan role and backend variables are configured. CI does not apply Terraform.

### terraform-apply.yml (Manual, Approval-Gated Infrastructure Apply)

The workflow runs only when manually dispatched from `main` with the explicit `apply` confirmation. Before use, create the role by applying Terraform from a trusted workstation and configure GitHub Environment `terraform-apply` with main-only deployments and required reviewers. The plan job uses the read-only plan role and displays the full plan in the workflow summary before approval. The approved job assumes the separate OIDC apply role via `AWS_TERRAFORM_APPLY_ROLE_ARN` and verifies and applies the same saved plan. The flow succeeded on 2026-12-02 with no infrastructure changes. A GitHub Actions artifact retains the binary plan for one day and may contain sensitive state; protect Actions access and do not use longer retention. Summary and logs can also contain values not marked sensitive. If the plan is stale, missing, or cannot be verified, start a new run and review its plan. The apply role can change application infrastructure and state, so review the commit, workflow, and plan before approving. Terraform apply remains manual; do not make it automatic.

### Infrastructure status and deployment

- The Terraform infrastructure and separate S3 backend bootstrap are merged on `main`. The state bucket and backend have been initialized. The application stack was imported, then destroyed and recreated successfully on 2026-12-02; the state bucket and Route 53 hosted zone were retained.
- Follow `docs/terraform-bootstrap-and-teardown.md`, the README, and issue #19 for bootstrap, review, deployment, verification, teardown, and recreation. Review and approve each saved plan before applying; infrastructure applies remain manual.
- Use Terraform 1.10 or later. The application stack uses an encrypted, versioned S3 backend with S3-native lockfiles, not DynamoDB. Bootstrap state is local: protect it, retain a secure backup, and avoid concurrent bootstrap operations.
- For a fresh environment, bootstrap the state bucket first, initialize the application backend, and apply a reviewed plan with `desired_count=0`; push an image before starting a task. The current service has one healthy task; `/health`, the NLP endpoint, and `/data/v1.2.1/71.json` have returned HTTP 200 through the ALB.
- The deployment workflow publishes both commit-specific and `latest` ECR tags. The verified running image was retagged as `latest`, the Terraform task definition references `latest`, and the first automated deployment succeeded.
- GitHub Actions deployment is restricted to `main` and uses a Terraform-managed OIDC role. The first automated deployment has succeeded. Terraform apply remains manual; do not add automatic infrastructure applies.
- The log group retains logs indefinitely. Terraform ignores changes to the ECS cluster's Service Connect default namespace to preserve its existing setting; manage that setting separately.
- HTTPS is live and was verified for `redenbot.com` on 2026-12-02 using its ACM DNS-validated certificate and existing public Route 53 zone. The ALB redirects HTTP to HTTPS and forwards to container port 80. Health, NLP, and data endpoints returned HTTP 200, and HTTP redirected to HTTPS.
- Verify ECS tasks and CloudWatch logs, target-group health, and the ALB endpoints. The ALB health check must use `/health`; `GET /` without `s` returns HTTP 400.
- Teardown/recreation testing is complete. ECR images and the CloudWatch log group were intentionally deleted during the test; the log group was recreated and currently retains logs indefinitely. Bootstrap-state backup remains outstanding. Never destroy the protected state bucket as part of application-stack teardown.

## Code Architecture

### Code Architecture

#### main.py Structure

**Key components**:
- `de_nlp`: spaCy German model loaded with disabled components (parser, lemmatizer, attribute_ruler, ner) for faster processing
- `es_nlp`: spaCy Spanish model loaded with disabled components (parser, lemmatizer, attribute_ruler, ner) for faster processing
- `token2obj(tok)`: Converts spaCy token to JSON object with text, POS tag, and grammatical case
- `get_tokens(doc)`: Maps document tokens to JSON array
- `read_root(lang, s)`: GET endpoint handler with language parameter
- `read_root_post(lang, item)`: POST endpoint handler with language parameter
- FastAPI routes for GET/POST multilingual analysis and static file serving

**Language routing**:
Routes check the `lang` parameter and use the appropriate spaCy model (de_nlp or es_nlp). Unsupported languages return HTTP 400 with error message "unsupported language".

**Pydantic model**:
```python
class Item(BaseModel):
    s: List[str]
```

### test_main.py Structure

Uses FastAPI TestClient for endpoint testing. Test cases cover:
- German language GET and POST requests
- Spanish language GET and POST requests
- Single and batch text processing
- Data endpoint versioning (v1.2.0, v1.2.1, v1.3.0 with language subdirectories)
- Error cases and status codes

All tests verify exact JSON response structure and status codes.

## Key Dependencies

From requirements.txt (75 packages total):
- **fastapi** (0.115.2): Web framework
- **spacy** (3.8.2): NLP library
- **de_core_news_md**: German language model (installed from GitHub release)
- **es_core_news_md**: Spanish language model (installed from GitHub release)
- **torch** (2.5.1): PyTorch for spaCy transformers (~190MB)
- **pytest** (8.3.3): Testing framework
- **uvicorn** (0.32.0): ASGI server
- **pydantic** (2.9.2): Data validation

## Common Issues and Workarounds

### 1. Git Submodule Not Initialized
**Issue**: German-Words submodule directory is empty
**Workaround**: Workflows use `actions/checkout@v4` with `submodules: recursive`
**Manual fix**: `git submodule update --init --recursive`

### 2. Permission Denied on Port 80
**Issue**: FastAPI cannot bind to port 80 without root privileges
**Note**: This only applies when running FastAPI **directly** (outside Docker). Inside Docker the process runs as root, so port 80 works fine. For local development outside Docker, use `--port 8000` or `--port 8080`.

### ⚠️ CRITICAL: Do NOT Change the Container Port
**The container MUST listen on port 80.** The Terraform ECS task definition and load balancer target group use port 80. Changing the container port without coordinated infrastructure changes would break the deployment.
- ✅ Correct: `CMD ["fastapi", "run", "main.py", "--port", "80"]`
- ❌ Wrong:   `CMD ["fastapi", "run", "main.py", "--port", "5000"]` (or any other port)

If you need to run the container locally on a different host port, use `-p <host_port>:80` — never change the **container** port.

### 3. Tests Must Run from src/ Directory
**Issue**: Relative imports and file paths in test_main.py assume working directory is src/
**Solution**: Always `cd src` before running pytest

## Making Code Changes

### Testing Your Changes

1. Install dependencies if needed for API work: `pip install -r requirements.txt`
2. **Run tests from src/ directory**: `cd src && python -m pytest -vv`
3. **Test locally with dev server**: `cd src && fastapi dev main.py --port 8000`
4. **Verify API responses**: Check http://127.0.0.1:8000/docs for interactive testing

### Validating Changes Before PR

1. Run the test suite: `cd src && python -m pytest -vv` (all parametrized cases for German and Spanish)
2. Build Docker image: `docker build -t rbnlp .`
3. Test containerized app: `docker run -d -p 5000:80 rbnlp && node testContainer.js http://localhost:5000`
4. Test both language endpoints manually:
   - `curl "http://localhost:8000/de?s=Das%20ist%20ein%20Test."`
   - `curl "http://localhost:8000/es?s=Esto%20es%20una%20prueba."`

### When to Update Tests

Update `src/test_main.py` if you:
- Modify API response structure
- Add/remove endpoints
- Change error handling behavior
- Modify data validation rules

## Important Notes

- **No linting configured**: Repository has no pylint, flake8, black, or other linting tools
- **No type checking**: No mypy or similar type checkers configured
- **Data files are committed**: The src/data/ directory contains 180MB+ of static JSON (version-controlled)
- **Multilingual support**: API now supports German (de) and Spanish (es) with separate spaCy models
- **Submodule dependency**: German-Words submodule must be initialized for production deployment
- **Python version locked**: Dockerfile and workflow explicitly use Python 3.12
- **Terraform source of truth**: ECS cluster/service/task definition and ALB resources are defined in `terraform/`; one task is healthy and the ALB endpoints have been verified.
- **Language-specific routing**: All endpoints require a language code (de or es) as the first path parameter

## Trust These Instructions

This documentation is based on verified exploration and testing of the repository. Only perform additional searches if:
- The instructions are incomplete for your specific task
- You discover the instructions are outdated or incorrect
- You are working on a completely new feature not covered here

For standard tasks (bug fixes, endpoint modifications, test updates), follow these instructions directly without additional exploration.
