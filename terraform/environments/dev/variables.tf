variable "region" {
  description = "Single AWS region for the temporary dev stack."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Short prefix used for resource names."
  type        = string
  default     = "serverless-ecommerce-portfolio"
}

variable "github_repository" {
  description = "Exact GitHub owner/repository allowed to assume the OIDC deploy role."
  type        = string
  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the exact owner/repository form, such as owner/aws-serverless-ecommerce-portfolio."
  }
}
