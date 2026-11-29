output "cloudfront_domain_name" {
  value       = aws_cloudfront_distribution.site.domain_name
  description = "Public HTTPS host for the temporary storefront."
}

output "cloudfront_url" {
  value       = "https://${aws_cloudfront_distribution.site.domain_name}"
  description = "Public URL for the temporary storefront."
}

output "cloudfront_distribution_id" {
  value       = aws_cloudfront_distribution.site.id
  description = "Used by the deployment workflow to invalidate the cache."
}

output "site_bucket_name" {
  value       = aws_s3_bucket.site.bucket
  description = "Private S3 bucket receiving frontend assets."
}

output "github_deploy_role_arn" {
  value       = aws_iam_role.github_deploy.arn
  description = "Set this as the AWS_ROLE_ARN variable in the protected GitHub dev environment."
}

output "products_table_name" { value = aws_dynamodb_table.products.name }
output "carts_table_name" { value = aws_dynamodb_table.carts.name }
output "orders_table_name" { value = aws_dynamodb_table.orders.name }
output "outbox_table_name" { value = aws_dynamodb_table.outbox.name }
output "orders_event_bus_name" { value = aws_cloudwatch_event_bus.orders.name }
output "fulfillment_queue_url" { value = aws_sqs_queue.fulfillment.url }
output "fulfillment_dlq_url" { value = aws_sqs_queue.fulfillment_dlq.url }
output "event_delivery_dlq_url" { value = aws_sqs_queue.event_delivery_dlq.url }
output "user_pool_id" { value = aws_cognito_user_pool.customers.id }
output "user_pool_client_id" { value = aws_cognito_user_pool_client.frontend.id }
output "region" { value = var.region }
output "account_id" { value = data.aws_caller_identity.current.account_id }
