mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-west-2a", "eu-west-2b"]
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

run "default_backend_is_independent_of_application" {
  command = plan

  variables {
    name   = "other-app"
    region = "us-east-1"
  }

  assert {
    condition     = output.terraform_state_backend_bucket_name == "rbnlp-tfstate-123456789012" && output.terraform_state_backend_region == "eu-west-2"
    error_message = "Backend defaults must not depend on application name or region."
  }

  assert {
    condition     = toset(one([for c in one(data.aws_iam_policy_document.github_actions_plan_assume_role.statement).condition : c.values if c.variable == "token.actions.githubusercontent.com:sub"])) == toset(["repo:Nordsword3m/rbnlp:ref:refs/heads/main"]) && toset(one([for c in one(data.aws_iam_policy_document.github_actions_plan_assume_role.statement).condition : c.values if c.variable == "token.actions.githubusercontent.com:aud"])) == toset(["sts.amazonaws.com"]) && length(one(data.aws_iam_policy_document.github_actions_plan_assume_role.statement).condition) == 2
    error_message = "The plan role must trust only the main branch subject and audience."
  }
}

run "custom_backend" {
  command = plan

  variables {
    terraform_state_bucket_name   = "custom-state-bucket"
    terraform_state_bucket_region = "us-west-2"
  }

  assert {
    condition     = output.terraform_state_backend_bucket_name == "custom-state-bucket" && output.terraform_state_backend_region == "us-west-2"
    error_message = "Backend outputs must reflect the configured bucket and region."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.github_actions_plan.statement : s.resources if s.sid == "ReadTerraformState"]), "arn:aws:s3:::custom-state-bucket/rbnlp/terraform.tfstate") && contains(one([for s in data.aws_iam_policy_document.github_actions_plan.statement : s.resources if s.sid == "ManageTerraformStateLock"]), "arn:aws:s3:::custom-state-bucket/rbnlp/terraform.tfstate.tflock")
    error_message = "Plan role state and lock permissions must use the configured bucket."
  }

  assert {
    condition     = toset(one([for s in data.aws_iam_policy_document.github_actions_plan.statement : s.actions if s.sid == "ReadTerraformState"])) == toset(["s3:GetObject"])
    error_message = "The plan role may only read the Terraform state object."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.github_actions_plan.statement : s.actions if s.sid == "ReadInfrastructureForPlan"]), "route53:ListHostedZones")
    error_message = "The plan role must be able to list hosted zones for the Route 53 zone data source."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.github_actions_plan.statement : s.actions if s.sid == "ReadInfrastructureForPlan"]), "route53:ListTagsForResource")
    error_message = "The plan role must be able to read hosted zone tags for the Route 53 zone data source."
  }
}
