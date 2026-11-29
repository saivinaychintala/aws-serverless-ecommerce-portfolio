output "state_bucket_name" {
  description = "Temporary S3 bucket used by the dev Terraform backend."
  value       = aws_s3_bucket.state.bucket
}
