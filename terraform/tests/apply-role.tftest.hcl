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

  mock_data "aws_route53_zone" {
    defaults = {
      zone_id = "Z0123456789"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

run "apply_role_is_environment_gated_and_scoped" {
  command = plan

  assert {
    condition     = toset(one([for c in one(data.aws_iam_policy_document.github_actions_apply_assume_role.statement).condition : c.values if c.variable == "token.actions.githubusercontent.com:sub"])) == toset(["repo:Nordsword3m/rbnlp:environment:terraform-apply"]) && toset(one([for c in one(data.aws_iam_policy_document.github_actions_apply_assume_role.statement).condition : c.values if c.variable == "token.actions.githubusercontent.com:aud"])) == toset(["sts.amazonaws.com"])
    error_message = "The apply role must trust only the terraform-apply GitHub Environment subject and AWS audience."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.actions if s.sid == "WriteTerraformState"]), "s3:PutObject") && contains(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.resources if s.sid == "WriteTerraformState"]), "arn:aws:s3:::rbnlp-tfstate-123456789012/rbnlp/terraform.tfstate")
    error_message = "The apply role may write only the configured Terraform state object."
  }

  assert {
    condition     = toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.resources if s.sid == "ManageRbnlpRoles"])) == toset(["arn:aws:iam::123456789012:role/rbnlp-ecs-task-execution", "arn:aws:iam::123456789012:role/rbnlp-github-actions-deploy", "arn:aws:iam::123456789012:role/rbnlp-github-actions-plan"])
    error_message = "The apply role may manage only the existing application roles and plan role, not itself."
  }

  assert {
    condition     = toset([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.sid if contains(s.actions, "ecs:DeregisterTaskDefinition")]) == toset(["DeregisterTaskDefinitions"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.actions if s.sid == "DeregisterTaskDefinitions"])) == toset(["ecs:DeregisterTaskDefinition"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.resources if s.sid == "DeregisterTaskDefinitions"])) == toset(["*"]) && one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "DeregisterTaskDefinitions"]) : c.test if c.variable == "aws:RequestedRegion"]) == "StringEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "DeregisterTaskDefinitions"]) : c.values if c.variable == "aws:RequestedRegion"])) == toset(["eu-west-2"])
    error_message = "Task definition deregistration requires wildcard resources and must be restricted to the configured region."
  }

  assert {
    condition     = toset([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.sid if contains(s.actions, "iam:AttachRolePolicy") || contains(s.actions, "iam:DetachRolePolicy")]) == toset(["ManageEcsExecutionManagedPolicy"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.actions if s.sid == "ManageEcsExecutionManagedPolicy"])) == toset(["iam:AttachRolePolicy", "iam:DetachRolePolicy"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.resources if s.sid == "ManageEcsExecutionManagedPolicy"])) == toset(["arn:aws:iam::123456789012:role/rbnlp-ecs-task-execution"]) && one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageEcsExecutionManagedPolicy"]) : c.test if c.variable == "iam:PolicyARN"]) == "ArnEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageEcsExecutionManagedPolicy"]) : c.values if c.variable == "iam:PolicyARN"])) == toset(["arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"])
    error_message = "Managed policy attachment and detachment must be limited to the ECS execution policy and execution role."
  }

  assert {
    condition     = toset([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.sid if contains(s.actions, "route53:ChangeResourceRecordSets")]) == toset(["ManageApplicationDnsRecords", "ManageCertificateValidationDnsRecords"]) && alltrue([for s in data.aws_iam_policy_document.github_actions_apply.statement : toset(s.resources) == toset(["arn:aws:route53:::hostedzone/Z0123456789"]) if contains(s.actions, "route53:ChangeResourceRecordSets")])
    error_message = "The apply role may change records only through the scoped statements in the configured hosted zone."
  }

  assert {
    condition     = one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationDnsRecords"]) : c.test if c.variable == "route53:ChangeResourceRecordSetsNormalizedRecordNames"]) == "ForAllValues:StringEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationDnsRecords"]) : c.values if c.variable == "route53:ChangeResourceRecordSetsNormalizedRecordNames"])) == toset(["redenbot.com"]) && one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationDnsRecords"]) : c.test if c.variable == "route53:ChangeResourceRecordSetsRecordTypes"]) == "ForAllValues:StringEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationDnsRecords"]) : c.values if c.variable == "route53:ChangeResourceRecordSetsRecordTypes"])) == toset(["A"])
    error_message = "Application DNS changes must be limited to the apex A record."
  }

  assert {
    condition     = one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageCertificateValidationDnsRecords"]) : c.test if c.variable == "route53:ChangeResourceRecordSetsNormalizedRecordNames"]) == "ForAllValues:StringLike" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageCertificateValidationDnsRecords"]) : c.values if c.variable == "route53:ChangeResourceRecordSetsNormalizedRecordNames"])) == toset(["_*.redenbot.com"]) && one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageCertificateValidationDnsRecords"]) : c.test if c.variable == "route53:ChangeResourceRecordSetsRecordTypes"]) == "ForAllValues:StringEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageCertificateValidationDnsRecords"]) : c.values if c.variable == "route53:ChangeResourceRecordSetsRecordTypes"])) == toset(["CNAME"])
    error_message = "Certificate validation DNS changes must be limited to underscore-prefixed CNAME records."
  }

  assert {
    condition     = toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationNetworkResources"]) : c.values if c.variable == "aws:ResourceTag/Environment"])) == toset(["rbnlp"]) && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationNetworkResources"]) : c.values if c.variable == "aws:ResourceTag/ManagedBy"])) == toset(["Terraform"]) && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "ManageApplicationNetworkResources"]) : c.values if c.variable == "aws:RequestedRegion"])) == toset(["eu-west-2"])
    error_message = "The apply role may modify only Terraform-managed application network resources in the configured region."
  }

  assert {
    condition     = toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "CreateApplicationNetworkResources"]) : c.values if c.variable == "aws:RequestTag/Environment"])) == toset(["rbnlp"]) && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "CreateApplicationNetworkResources"]) : c.values if c.variable == "aws:RequestTag/ManagedBy"])) == toset(["Terraform"])
    error_message = "The apply role may create only resources tagged for this Terraform-managed application."
  }

  assert {
    condition     = toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : one(s.condition).values if s.sid == "CreateRequiredServiceLinkedRoles"])) == toset(["ecs.amazonaws.com", "elasticloadbalancing.amazonaws.com"])
    error_message = "The apply role may create service-linked roles only for ECS and Elastic Load Balancing."
  }
}

run "deregister_task_definitions_uses_configured_region" {
  command = plan

  variables {
    region = "us-east-1"
  }

  assert {
    condition     = toset([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.sid if contains(s.actions, "ecs:DeregisterTaskDefinition")]) == toset(["DeregisterTaskDefinitions"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.actions if s.sid == "DeregisterTaskDefinitions"])) == toset(["ecs:DeregisterTaskDefinition"]) && toset(one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.resources if s.sid == "DeregisterTaskDefinitions"])) == toset(["*"]) && one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "DeregisterTaskDefinitions"]) : c.test if c.variable == "aws:RequestedRegion"]) == "StringEquals" && toset(one([for c in one([for s in data.aws_iam_policy_document.github_actions_apply.statement : s.condition if s.sid == "DeregisterTaskDefinitions"]) : c.values if c.variable == "aws:RequestedRegion"])) == toset(["us-east-1"])
    error_message = "Task definition deregistration must use wildcard resources and follow the configured non-default region."
  }
}
