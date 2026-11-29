resource "random_id" "suffix" {
  byte_length = 4
}

locals {
  state_bucket_name = "${var.project_name}-tfstate-${random_id.suffix.hex}"
}

resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:This temporary state bucket is private and short-lived; server access logging would add another bucket with limited value.
  #checkov:skip=CKV_AWS_144:Cross-region replication adds recurring storage and transfer costs to a disposable single-region backend.
  #checkov:skip=CKV_AWS_145:The backend uses SSE-S3; Terraform state here has no credentials and a CMK would add ongoing key costs.
  #checkov:skip=CKV2_AWS_62:The state bucket has no event-driven consumer, so bucket notifications are unnecessary.
  bucket        = local.state_bucket_name
  force_destroy = true
  tags = {
    Purpose = "Temporary Terraform state for the portfolio demo"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "state_tls" {
  bucket = aws_s3_bucket.state.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_s3_bucket.state.arn,
        "${aws_s3_bucket.state.arn}/*",
      ]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
  depends_on = [aws_s3_bucket_public_access_block.state]
}
