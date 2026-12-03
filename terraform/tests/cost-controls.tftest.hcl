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
    condition     = length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if try(rule.selection.tagPatternList, []) == ["*"] && rule.selection.tagStatus == "tagged" && rule.selection.countType == "imageCountMoreThan" && rule.selection.countNumber == 10 && rule.action.type == "expire"]) == 1
    error_message = "The ECR policy must retain 10 recent tagged images by default."
  }

  assert {
    condition     = length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if rule.selection.tagStatus == "untagged"]) == 1 && length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if rule.selection.tagStatus == "untagged" && rule.selection.countType == "sinceImagePushed" && try(rule.selection.countUnit, "") == "days" && rule.selection.countNumber == 1 && rule.action.type == "expire"]) == 1
    error_message = "The ECR policy must expire untagged images after one day."
  }

  assert {
    condition     = length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if try(rule.selection.tagPatternList, []) == ["latest"] && rule.selection.tagStatus == "tagged" && rule.selection.countType == "imageCountMoreThan" && rule.selection.countNumber == 1 && rule.action.type == "expire"]) == 1
    error_message = "The ECR policy must protect the latest image with a dedicated retention rule."
  }

  assert {
    condition     = [for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule.rulePriority if try(rule.selection.tagPatternList, []) == ["latest"]][0] < [for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule.rulePriority if try(rule.selection.tagPatternList, []) == ["*"]][0]
    error_message = "The latest image retention rule must take priority over generic tagged-image expiration."
  }
}

run "minimum_retention_overrides" {
  command = plan

  variables {
    log_retention_in_days     = 7
    ecr_image_retention_count = 3
  }

  assert {
    condition     = aws_cloudwatch_log_group.main.retention_in_days == 7
    error_message = "The configured log retention must be applied."
  }

  assert {
    condition     = length([for rule in jsondecode(aws_ecr_lifecycle_policy.main.policy).rules : rule if try(rule.selection.tagPatternList, []) == ["*"] && rule.selection.countType == "imageCountMoreThan" && rule.selection.countNumber == 3]) == 1
    error_message = "The minimum retention must preserve three distinct tagged images."
  }
}

run "reject_fewer_than_two_backups" {
  command = plan

  variables {
    ecr_image_retention_count = 2
  }

  expect_failures = [var.ecr_image_retention_count]
}

run "reject_fractional_image_retention" {
  command = plan

  variables {
    ecr_image_retention_count = 3.5
  }

  expect_failures = [var.ecr_image_retention_count]
}
