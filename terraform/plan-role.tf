data "aws_caller_identity" "current" {}

locals {
  terraform_state_bucket_name = coalesce(var.terraform_state_bucket_name, "${var.name}-tfstate-${data.aws_caller_identity.current.account_id}")
  terraform_state_bucket_arn  = "arn:aws:s3:::${local.terraform_state_bucket_name}"
  terraform_state_object_arn  = "${local.terraform_state_bucket_arn}/rbnlp/terraform.tfstate"
  terraform_lock_object_arn   = "${local.terraform_state_object_arn}.tflock"
}

data "aws_iam_policy_document" "github_actions_plan_assume_role" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:Nordsword3m/rbnlp:pull_request_target",
        "repo:Nordsword3m/rbnlp:ref:refs/heads/main",
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:job_workflow_ref"
      values = [
        "Nordsword3m/rbnlp/.github/workflows/terraform-validate.yml@refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "github_actions_plan" {
  name               = "${var.name}-github-actions-plan"
  assume_role_policy = data.aws_iam_policy_document.github_actions_plan_assume_role.json
}

data "aws_iam_policy_document" "github_actions_plan" {
  statement {
    sid       = "ReadTerraformStateBucket"
    actions   = ["s3:GetBucketLocation", "s3:ListBucket"]
    resources = [local.terraform_state_bucket_arn]
  }

  statement {
    sid       = "ReadTerraformState"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = [local.terraform_state_object_arn]
  }

  statement {
    sid       = "ManageTerraformStateLock"
    actions   = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
    resources = [local.terraform_lock_object_arn]
  }

  statement {
    sid = "ReadInfrastructureForPlan"
    actions = [
      "acm:DescribeCertificate",
      "acm:ListTagsForCertificate",
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeInternetGateways",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSubnets",
      "ec2:DescribeTags",
      "ec2:DescribeVpcAttribute",
      "ec2:DescribeVpcs",
      "ec2:DescribeNetworkAcls",
      "ecr:DescribeRepositories",
      "ecr:ListTagsForResource",
      "ecs:DescribeClusters",
      "ecs:DescribeServices",
      "ecs:DescribeTaskDefinition",
      "ecs:ListTagsForResource",
      "elasticloadbalancing:DescribeListenerCertificates",
      "elasticloadbalancing:DescribeListenerAttributes",
      "elasticloadbalancing:DescribeListeners",
      "elasticloadbalancing:DescribeLoadBalancerAttributes",
      "elasticloadbalancing:DescribeLoadBalancers",
      "elasticloadbalancing:DescribeTags",
      "elasticloadbalancing:DescribeTargetGroupAttributes",
      "elasticloadbalancing:DescribeTargetGroups",
      "iam:GetOpenIDConnectProvider",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:ListRoleTags",
      "logs:DescribeLogGroups",
      "logs:ListTagsForResource",
      "route53:GetChange",
      "route53:GetHostedZone",
      "route53:ListHostedZonesByName",
      "route53:ListResourceRecordSets",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_actions_plan" {
  name   = "${var.name}-github-actions-plan"
  role   = aws_iam_role.github_actions_plan.id
  policy = data.aws_iam_policy_document.github_actions_plan.json
}
