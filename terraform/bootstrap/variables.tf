variable "name" {
  description = "Name prefix for the Terraform state resources."
  type        = string
  default     = "rbnlp"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,24}[a-z0-9]$", var.name)) && !can(regex("--", var.name)) && !startswith(var.name, "internal-")
    error_message = "The name must be 2-26 lowercase letters, digits or single hyphens, start and end with a letter or digit, and not start with internal-."
  }
}

variable "region" {
  description = "AWS region for the Terraform state resources."
  type        = string
  default     = "eu-west-2"
}
