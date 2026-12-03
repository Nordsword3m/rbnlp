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

run "finite_log_and_ecr_retention" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.main.retention_in_days == 30
    error_message = "ECS application logs must retain 30 days by default."
  }

  assert {
    condition     = aws_ecr_lifecycle_policy.main.repository == aws_ecr_repository.main.name
    error_message = "The ECR lifecycle policy must target the application repository."
  }

  assert {
    condition     = contains([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule.selection.countNumber], 10)
    error_message = "The ECR policy must retain the configured number of rollback images."
  }

  assert {
    condition     = length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if try(rule.selection.tagPatternList, []) == ["latest*"] && rule.selection.countNumber == 1]) == 1
    error_message = "The ECR policy must protect the latest image with a dedicated retention rule."
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule.rulePriority if try(rule.selection.tagPatternList, []) == ["latest*"]][0] < [for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule.rulePriority if try(rule.selection.tagPatternList, []) == ["*"]][0]
    error_message = "The latest image retention rule must take priority over generic tagged-image expiration."
  }
}
