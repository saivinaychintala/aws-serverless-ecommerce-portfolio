variable "project_name" {
  description = "Prefix for the account-level cost alert."
  type        = string
  default     = "serverless-ecommerce-portfolio"
}

variable "budget_alert_email" {
  description = "Email address that receives monthly actual-cost alerts."
  type        = string
  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_alert_email))
    error_message = "Set budget_alert_email to a valid email address."
  }
}
