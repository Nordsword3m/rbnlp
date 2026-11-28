variable "name" {
  description = "Name prefix for the environment and its resources."
  type        = string
  default     = "rbnlp"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,24}[a-z0-9]$", var.name)) && !can(regex("--", var.name)) && !startswith(var.name, "internal-")
    error_message = "The name must be 2-26 lowercase letters, digits or single hyphens, start and end with a letter or digit, and not start with internal-."
  }
}

variable "region" {
  description = "AWS region for the environment."
  type        = string
  default     = "eu-west-2"
}

variable "terraform_state_bucket_name" {
  description = "S3 bucket name used by the Terraform backend. Defaults to rbnlp-tfstate-<account_id> when unset."
  type        = string
  default     = null
  nullable    = true
}

variable "terraform_state_bucket_region" {
  description = "AWS region of the Terraform backend state bucket. Defaults to eu-west-2 when unset."
  type        = string
  default     = "eu-west-2"
  nullable    = false
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets in distinct availability zones."
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) >= 2
    error_message = "At least two public subnets are required for the load balancer."
  }
}

variable "container_image" {
  description = "Container image URI; defaults to the created ECR repository's latest tag."
  type        = string
  default     = null
}

variable "task_cpu" {
  description = "CPU units for the Fargate task (256 = 0.25 vCPU)."
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Memory in MiB for the Fargate task."
  type        = number
  default     = 1024
}

variable "desired_count" {
  description = "Number of ECS tasks; use zero until the image is available."
  type        = number
  default     = 1

  validation {
    condition     = var.desired_count >= 0 && floor(var.desired_count) == var.desired_count
    error_message = "The desired count must be a non-negative integer."
  }
}
