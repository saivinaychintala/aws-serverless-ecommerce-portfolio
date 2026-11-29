variable "project_name" {
  description = "Short name used to tag portfolio resources."
  type        = string
  default     = "serverless-ecommerce-portfolio"
}

variable "region" {
  description = "AWS region for the demo stack."
  type        = string
  default     = "ap-south-1"
}
