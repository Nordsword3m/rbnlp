output "vpc_id" {
  description = "The created VPC ID."
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "The public subnet IDs."
  value       = aws_subnet.public[*].id
}

output "ecr_repository_url" {
  description = "The ECR repository URI, without an image tag."
  value       = aws_ecr_repository.main.repository_url
}

output "task_definition_arn" {
  description = "The ARN of the managed task definition."
  value       = aws_ecs_task_definition.main.arn
}

output "execution_role_arn" {
  description = "The ECS task execution role ARN."
  value       = aws_iam_role.execution.arn
}

output "github_actions_deploy_role_arn" {
  description = "The IAM role GitHub Actions assumes to publish images and deploy the ECS service."
  value       = aws_iam_role.github_actions_deploy.arn
}

output "github_actions_plan_role_arn" {
  description = "The IAM plan role, with read-only state access and permissions to manage the state lock file."
  value       = aws_iam_role.github_actions_plan.arn
}

output "github_actions_apply_role_arn" {
  description = "The IAM apply role, trusted only by the protected terraform-apply GitHub Environment."
  value       = aws_iam_role.github_actions_apply.arn
}

output "terraform_state_backend_bucket_name" {
  description = "Terraform backend bucket name expected by the plan role and workflow."
  value       = local.terraform_state_bucket_name
}

output "terraform_state_backend_region" {
  description = "Terraform backend bucket region expected by the plan role and workflow."
  value       = var.terraform_state_bucket_region
}

output "log_group_name" {
  description = "The CloudWatch log group for application logs."
  value       = aws_cloudwatch_log_group.main.name
}

output "cluster_name" {
  description = "The created ECS cluster."
  value       = aws_ecs_cluster.main.name
}

output "ecs_service" {
  description = "The created service."
  value       = aws_ecs_service.main.name
}

output "load_balancer" {
  description = "The created load balancer."
  value       = aws_lb.main.arn
}

output "load_balancer_dns_name" {
  description = "The public DNS name of the load balancer."
  value       = aws_lb.main.dns_name
}

output "listener" {
  description = "The HTTP redirect listener ARN."
  value       = aws_lb_listener.http.arn
}

output "https_listener" {
  description = "The HTTPS listener ARN."
  value       = aws_lb_listener.https.arn
}

output "target_group" {
  description = "The created target group."
  value       = aws_lb_target_group.main.arn
}
