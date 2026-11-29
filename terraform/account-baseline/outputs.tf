output "monthly_budget_name" {
  value       = aws_budgets_budget.monthly.name
  description = "Monthly alert target; an AWS Budget is not a spending cap."
}
