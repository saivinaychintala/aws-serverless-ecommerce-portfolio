data "aws_caller_identity" "current" {}

resource "random_id" "site_suffix" {
  byte_length = 4
}

locals {
  name_prefix = "${var.project_name}-dev"
  site_bucket = "${var.project_name}-site-${random_id.site_suffix.hex}"
  lambda_definitions = {
    products = {
      handler = "products.handler"
      timeout = 10
      memory  = 256
      env = {
        PRODUCTS_TABLE = aws_dynamodb_table.products.name
      }
    }
    cart = {
      handler = "cart.handler"
      timeout = 10
      memory  = 256
      env = {
        CARTS_TABLE = aws_dynamodb_table.carts.name
      }
    }
    orders = {
      handler = "orders.handler"
      timeout = 15
      memory  = 256
      env = {
        CARTS_TABLE    = aws_dynamodb_table.carts.name
        PRODUCTS_TABLE = aws_dynamodb_table.products.name
        ORDERS_TABLE   = aws_dynamodb_table.orders.name
        OUTBOX_TABLE   = aws_dynamodb_table.outbox.name
      }
    }
    outbox_relay = {
      handler = "outbox-relay.handler"
      timeout = 15
      memory  = 256
      env = {
        EVENT_BUS_NAME = aws_cloudwatch_event_bus.orders.name
      }
    }
    fulfillment = {
      handler = "fulfillment.handler"
      timeout = 20
      memory  = 256
      env = {
        ORDERS_TABLE = aws_dynamodb_table.orders.name
      }
    }
  }

  lambda_data_access = {
    products = [
      { actions = ["dynamodb:Scan"], resources = [aws_dynamodb_table.products.arn] },
      { actions = ["dynamodb:Query"], resources = [aws_dynamodb_table.products.arn, "${aws_dynamodb_table.products.arn}/index/category-index"] },
    ]
    cart = [
      { actions = ["dynamodb:GetItem", "dynamodb:PutItem"], resources = [aws_dynamodb_table.carts.arn] },
    ]
    orders = [
      { actions = ["dynamodb:GetItem", "dynamodb:BatchGetItem"], resources = [aws_dynamodb_table.products.arn, aws_dynamodb_table.carts.arn, aws_dynamodb_table.orders.arn] },
      { actions = ["dynamodb:TransactWriteItems"], resources = [aws_dynamodb_table.orders.arn, aws_dynamodb_table.outbox.arn, aws_dynamodb_table.carts.arn] },
    ]
    outbox_relay = [
      { actions = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator", "dynamodb:ListStreams"], resources = [aws_dynamodb_table.outbox.stream_arn] },
      { actions = ["events:PutEvents"], resources = [aws_cloudwatch_event_bus.orders.arn] },
      { actions = ["sqs:SendMessage"], resources = [aws_sqs_queue.event_delivery_dlq.arn] },
    ]
    fulfillment = [
      { actions = ["dynamodb:UpdateItem"], resources = [aws_dynamodb_table.orders.arn] },
      { actions = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ChangeMessageVisibility"], resources = [aws_sqs_queue.fulfillment.arn] },
    ]
  }

  api_routes = {
    "GET /api/products"         = { lambda = "products", protected = false }
    "GET /api/cart"             = { lambda = "cart", protected = true }
    "PUT /api/cart"             = { lambda = "cart", protected = true }
    "POST /api/orders"          = { lambda = "orders", protected = true }
    "GET /api/orders/{orderId}" = { lambda = "orders", protected = true }
  }
}

data "archive_file" "lambda" {
  for_each    = local.lambda_definitions
  type        = "zip"
  source_file = "${path.root}/../../../services/api/dist/${each.key == "outbox_relay" ? "outbox-relay" : each.key}.mjs"
  output_path = "${path.root}/../../../services/api/dist/${each.key}.zip"
}

resource "aws_dynamodb_table" "products" {
  #checkov:skip=CKV_AWS_119:This temporary test catalog uses DynamoDB server-side encryption with an AWS-owned key; no customer data is stored.
  #checkov:skip=CKV_AWS_28:Point-in-time recovery is disabled to keep the temporary, seeded demo low-cost; no real orders are stored.
  name         = "${local.name_prefix}-products"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "productId"
  attribute {
    name = "productId"
    type = "S"
  }
  attribute {
    name = "category"
    type = "S"
  }
  global_secondary_index {
    name            = "category-index"
    projection_type = "ALL"
    key_schema {
      attribute_name = "category"
      key_type       = "HASH"
    }
  }
  server_side_encryption { enabled = true }
  point_in_time_recovery { enabled = false }
}

resource "aws_dynamodb_table" "carts" {
  #checkov:skip=CKV_AWS_119:This temporary cart table uses DynamoDB server-side encryption with an AWS-owned key; no customer data is stored.
  #checkov:skip=CKV_AWS_28:Point-in-time recovery is disabled to keep the temporary demo low-cost; cart data is disposable.
  name         = "${local.name_prefix}-carts"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "userId"
  attribute {
    name = "userId"
    type = "S"
  }
  ttl {
    attribute_name = "expiresAt"
    enabled        = true
  }
  server_side_encryption { enabled = true }
  point_in_time_recovery { enabled = false }
}

resource "aws_dynamodb_table" "orders" {
  #checkov:skip=CKV_AWS_119:This temporary mock-order table uses DynamoDB server-side encryption with an AWS-owned key; no payment or customer data is stored.
  #checkov:skip=CKV_AWS_28:Point-in-time recovery is disabled because demo orders are disposable and the stack is destroyed after use.
  name         = "${local.name_prefix}-orders"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "orderId"
  attribute {
    name = "orderId"
    type = "S"
  }
  server_side_encryption { enabled = true }
  point_in_time_recovery { enabled = false }
}

resource "aws_dynamodb_table" "outbox" {
  #checkov:skip=CKV_AWS_119:This temporary outbox uses DynamoDB server-side encryption with an AWS-owned key and contains only mock order events.
  #checkov:skip=CKV_AWS_28:Point-in-time recovery is disabled because the outbox and its demo events are disposable.
  name             = "${local.name_prefix}-outbox"
  billing_mode     = "PAY_PER_REQUEST"
  hash_key         = "eventId"
  stream_enabled   = true
  stream_view_type = "NEW_IMAGE"
  attribute {
    name = "eventId"
    type = "S"
  }
  server_side_encryption { enabled = true }
  point_in_time_recovery { enabled = false }
}

resource "aws_cognito_user_pool" "customers" {
  name                     = "${local.name_prefix}-customers"
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]
  deletion_protection      = "INACTIVE"
  admin_create_user_config {
    allow_admin_create_user_only = true
    invite_message_template {
      email_subject = "Your Fieldgoods demo account"
      email_message = "Welcome to the portfolio demo. Username: {username}. Temporary password: {####}."
    }
  }
  password_policy {
    minimum_length                   = 10
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = false
    require_uppercase                = true
    temporary_password_validity_days = 7
  }
  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }
}

resource "aws_cognito_user_pool_client" "frontend" {
  name                          = "${local.name_prefix}-frontend"
  user_pool_id                  = aws_cognito_user_pool.customers.id
  generate_secret               = false
  prevent_user_existence_errors = "ENABLED"
  enable_token_revocation       = true
  explicit_auth_flows           = ["ALLOW_USER_SRP_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  refresh_token_validity        = 7
  access_token_validity         = 1
  id_token_validity             = 1
  token_validity_units {
    access_token  = "hours"
    id_token      = "hours"
    refresh_token = "days"
  }
}

resource "aws_cloudwatch_event_bus" "orders" {
  name = "${local.name_prefix}-orders"
}

resource "aws_sqs_queue" "fulfillment_dlq" {
  name                      = "${local.name_prefix}-fulfillment-dlq"
  message_retention_seconds = 345600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "fulfillment" {
  name                       = "${local.name_prefix}-fulfillment"
  visibility_timeout_seconds = 180
  message_retention_seconds  = 345600
  sqs_managed_sse_enabled    = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.fulfillment_dlq.arn
    maxReceiveCount     = 3
  })
}

resource "aws_sqs_queue" "event_delivery_dlq" {
  name                      = "${local.name_prefix}-event-delivery-dlq"
  message_retention_seconds = 345600
  sqs_managed_sse_enabled   = true
}

resource "aws_cloudwatch_event_rule" "order_placed" {
  name           = "${local.name_prefix}-order-placed"
  event_bus_name = aws_cloudwatch_event_bus.orders.name
  event_pattern = jsonencode({
    source        = ["portfolio.ecommerce.orders"]
    "detail-type" = ["OrderPlaced"]
  })
}

resource "aws_cloudwatch_event_target" "fulfillment" {
  rule           = aws_cloudwatch_event_rule.order_placed.name
  event_bus_name = aws_cloudwatch_event_bus.orders.name
  target_id      = "fulfillment-queue"
  arn            = aws_sqs_queue.fulfillment.arn
  retry_policy {
    maximum_event_age_in_seconds = 3600
    maximum_retry_attempts       = 2
  }
  dead_letter_config {
    arn = aws_sqs_queue.event_delivery_dlq.arn
  }
  depends_on = [
    aws_sqs_queue_policy.fulfillment_from_events,
    aws_sqs_queue_policy.event_delivery_dlq,
  ]
}

resource "aws_sqs_queue_policy" "fulfillment_from_events" {
  queue_url = aws_sqs_queue.fulfillment.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowMatchingEventBridgeRule"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.fulfillment.arn
      Condition = { ArnEquals = { "aws:SourceArn" = aws_cloudwatch_event_rule.order_placed.arn } }
    }]
  })
}

resource "aws_sqs_queue_policy" "event_delivery_dlq" {
  queue_url = aws_sqs_queue.event_delivery_dlq.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowMatchingEventBridgeRule"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.event_delivery_dlq.arn
      Condition = { ArnEquals = { "aws:SourceArn" = aws_cloudwatch_event_rule.order_placed.arn } }
    }]
  })
}

resource "aws_cloudwatch_log_group" "lambda" {
  #checkov:skip=CKV_AWS_158:CloudWatch encrypts log data at rest by default; a customer-managed key adds recurring cost for this temporary demo.
  #checkov:skip=CKV_AWS_338:Seven-day retention bounds storage for a short-lived demo; production retention must follow the operator's policy.
  for_each          = local.lambda_definitions
  name              = "/aws/lambda/${local.name_prefix}-${replace(each.key, "_", "-")}"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "api" {
  #checkov:skip=CKV_AWS_158:CloudWatch encrypts log data at rest by default; a customer-managed key adds recurring cost for this temporary demo.
  #checkov:skip=CKV_AWS_338:Seven-day retention bounds storage for a short-lived demo; production retention must follow the operator's policy.
  name              = "/aws/apigateway/${local.name_prefix}"
  retention_in_days = 7
}

data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  for_each           = local.lambda_definitions
  name               = "${local.name_prefix}-${replace(each.key, "_", "-")}-execution"
  assume_role_policy = data.aws_iam_policy_document.lambda_trust.json
}

resource "aws_iam_role_policy" "lambda" {
  for_each = local.lambda_definitions
  name     = "${local.name_prefix}-${replace(each.key, "_", "-")}-runtime"
  role     = aws_iam_role.lambda[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Sid      = "WriteFunctionLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = ["${aws_cloudwatch_log_group.lambda[each.key].arn}:*"]
      }
      ], [for access in local.lambda_data_access[each.key] : {
        Effect   = "Allow"
        Action   = access.actions
        Resource = access.resources
    }])
  })
}

resource "aws_lambda_function" "app" {
  #checkov:skip=CKV_AWS_116:Failure handling is attached to the invocation source: HTTP callers receive synchronous errors, DynamoDB Streams use an on-failure destination, and SQS uses redrive.
  #checkov:skip=CKV_AWS_117:Functions use AWS public service endpoints and do not need private networking; adding a VPC and NAT path raises demo cost.
  #checkov:skip=CKV_AWS_173:Environment variables contain resource names only; AWS-managed Lambda encryption is sufficient because the demo stores no secrets.
  #checkov:skip=CKV_AWS_272:This portfolio demo does not configure AWS Signer; protected main-branch deployment and a reviewer gate protect the app workflow.
  #checkov:skip=CKV_AWS_50:Active X-Ray tracing is disabled to avoid trace charges for this temporary demo; CloudWatch logs provide basic diagnostics.
  for_each                       = local.lambda_definitions
  function_name                  = "${local.name_prefix}-${replace(each.key, "_", "-")}"
  role                           = aws_iam_role.lambda[each.key].arn
  runtime                        = "nodejs24.x"
  handler                        = each.value.handler
  filename                       = data.archive_file.lambda[each.key].output_path
  source_code_hash               = data.archive_file.lambda[each.key].output_base64sha256
  timeout                        = each.value.timeout
  memory_size                    = each.value.memory
  reserved_concurrent_executions = 2
  architectures                  = ["arm64"]
  environment {
    variables = each.value.env
  }
  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy.lambda,
  ]
}

resource "aws_lambda_event_source_mapping" "outbox" {
  event_source_arn                   = aws_dynamodb_table.outbox.stream_arn
  function_name                      = aws_lambda_function.app["outbox_relay"].arn
  starting_position                  = "TRIM_HORIZON"
  batch_size                         = 10
  maximum_batching_window_in_seconds = 1
  maximum_retry_attempts             = 3
  maximum_record_age_in_seconds      = 3600
  bisect_batch_on_function_error     = true
  destination_config {
    on_failure { destination_arn = aws_sqs_queue.event_delivery_dlq.arn }
  }
}

resource "aws_lambda_event_source_mapping" "fulfillment" {
  event_source_arn                   = aws_sqs_queue.fulfillment.arn
  function_name                      = aws_lambda_function.app["fulfillment"].arn
  batch_size                         = 5
  maximum_batching_window_in_seconds = 1
  function_response_types            = ["ReportBatchItemFailures"]
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_deploy_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repository}:environment:dev"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name               = "${local.name_prefix}-github-deploy"
  assume_role_policy = data.aws_iam_policy_document.github_deploy_trust.json
}

data "aws_iam_policy_document" "github_deploy" {
  statement {
    sid       = "UpdatePortfolioFunctions"
    actions   = ["lambda:GetFunction", "lambda:GetFunctionConfiguration", "lambda:UpdateFunctionCode"]
    resources = [for function in aws_lambda_function.app : function.arn]
  }
  statement {
    sid       = "ListFrontendBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.site.arn]
  }
  statement {
    sid       = "WriteFrontendAssets"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.site.arn}/*"]
  }
  statement {
    sid       = "InvalidatePortfolioDistribution"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = [aws_cloudfront_distribution.site.arn]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  name   = "${local.name_prefix}-github-app-deploy"
  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.github_deploy.json
}

resource "aws_apigatewayv2_api" "http" {
  name          = "${local.name_prefix}-http"
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "PUT", "POST", "OPTIONS"]
    allow_headers = ["authorization", "content-type", "idempotency-key"]
    max_age       = 300
  }
}

resource "aws_apigatewayv2_authorizer" "jwt" {
  api_id           = aws_apigatewayv2_api.http.id
  name             = "${local.name_prefix}-cognito-jwt"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]
  jwt_configuration {
    audience = [aws_cognito_user_pool_client.frontend.id]
    issuer   = "https://cognito-idp.${var.region}.amazonaws.com/${aws_cognito_user_pool.customers.id}"
  }
}

resource "aws_apigatewayv2_integration" "lambda" {
  for_each               = local.lambda_definitions
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.app[each.key].invoke_arn
  payload_format_version = "2.0"
  timeout_milliseconds   = 29000
}

resource "aws_apigatewayv2_route" "api" {
  #checkov:skip=CKV_AWS_309:The catalog route is intentionally public; cart and order routes use the Cognito JWT authorizer.
  for_each           = local.api_routes
  api_id             = aws_apigatewayv2_api.http.id
  route_key          = each.key
  target             = "integrations/${aws_apigatewayv2_integration.lambda[each.value.lambda].id}"
  authorization_type = each.value.protected ? "JWT" : "NONE"
  authorizer_id      = each.value.protected ? aws_apigatewayv2_authorizer.jwt.id : null
}

resource "aws_lambda_permission" "api_gateway" {
  for_each       = toset(["products", "cart", "orders"])
  statement_id   = "AllowHttpApiInvoke-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.app[each.key].function_name
  principal      = "apigateway.amazonaws.com"
  source_arn     = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
  source_account = data.aws_caller_identity.current.account_id
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true
  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api.arn
    format = jsonencode({
      requestId      = "$context.requestId"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      responseLength = "$context.responseLength"
    })
  }
  default_route_settings {
    throttling_burst_limit   = 20
    throttling_rate_limit    = 10
    detailed_metrics_enabled = true
  }
}

resource "aws_s3_bucket" "site" {
  #checkov:skip=CKV_AWS_18:This public demo has no real customer data; access logging would add another bucket and retain visitor metadata.
  #checkov:skip=CKV_AWS_144:Cross-region replication adds cost and is outside this single-region temporary demo.
  #checkov:skip=CKV_AWS_145:The private site bucket uses SSE-S3; a customer-managed KMS key is unnecessary for public static assets.
  #checkov:skip=CKV2_AWS_62:The static asset bucket has no event-driven consumer, so bucket notifications are unnecessary.
  bucket        = local.site_bucket
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "site" {
  bucket = aws_s3_bucket.site.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    id     = "expire-old-assets-and-abort-uploads"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 7 }
    expiration { expired_object_delete_marker = true }
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket                  = aws_s3_bucket.site.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id
  rule { object_ownership = "BucketOwnerEnforced" }
}

resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "${local.name_prefix}-site-oac"
  description                       = "CloudFront access to the private portfolio site bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_function" "spa_rewrite" {
  name    = "${local.name_prefix}-spa-rewrite"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = <<-JS
    function handler(event) {
      var request = event.request;
      if (request.uri.indexOf("/api/") !== 0 && request.uri.indexOf(".") === -1) {
        request.uri = "/index.html";
      }
      return request;
    }
  JS
}

resource "aws_cloudfront_cache_policy" "site" {
  name        = "${local.name_prefix}-site-cache"
  min_ttl     = 0
  default_ttl = 3600
  max_ttl     = 86400
  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_brotli = true
    enable_accept_encoding_gzip   = true
    cookies_config { cookie_behavior = "none" }
    headers_config { header_behavior = "none" }
    query_strings_config { query_string_behavior = "none" }
  }
}

resource "aws_cloudfront_cache_policy" "api" {
  name        = "${local.name_prefix}-api-no-cache"
  min_ttl     = 0
  default_ttl = 0
  max_ttl     = 0
  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_brotli = false
    enable_accept_encoding_gzip   = false
    cookies_config { cookie_behavior = "none" }
    headers_config { header_behavior = "none" }
    query_strings_config { query_string_behavior = "none" }
  }
}

resource "aws_cloudfront_response_headers_policy" "security" {
  #checkov:skip=CKV_AWS_259:HSTS is set for one year with subdomains; preload is not advertised because this stack has no customer-owned domain.
  name = "${local.name_prefix}-security-headers"
  security_headers_config {
    content_type_options { override = true }
    frame_options {
      frame_option = "DENY"
      override     = true
    }
    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }
    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      preload                    = false
      override                   = true
    }
  }
}

resource "aws_cloudfront_origin_request_policy" "api" {
  name = "${local.name_prefix}-api-headers"
  cookies_config { cookie_behavior = "none" }
  headers_config {
    header_behavior = "whitelist"
    headers { items = ["Authorization", "Content-Type", "Idempotency-Key", "Origin"] }
  }
  query_strings_config { query_string_behavior = "all" }
}

resource "aws_cloudfront_distribution" "site" {
  #checkov:skip=CKV2_AWS_42:The demo uses its CloudFront hostname and AWS-managed default certificate; custom domain certificates are an optional extension.
  #checkov:skip=CKV2_AWS_47:The WAF managed-rule requirement is intentionally left to the separately cost-reviewed WAF extension.
  #checkov:skip=CKV_AWS_68:WAF is disabled in the low-cost default stack and documented as an opt-in extension.
  #checkov:skip=CKV_AWS_86:CloudFront access logs retain visitor metadata and add storage cost; the demo logs no visitor IP address.
  #checkov:skip=CKV_AWS_174:The CloudFront-managed default certificate is required for the generated hostname; custom certificate policies need a custom domain.
  #checkov:skip=CKV_AWS_310:This temporary demo has one S3 origin and one API origin; failover origins would add unused resources.
  #checkov:skip=CKV_AWS_374:The portfolio storefront is globally viewable; geography restrictions are not part of the demo requirements.
  enabled             = true
  comment             = "Temporary serverless ecommerce portfolio demo"
  default_root_object = "index.html"
  price_class         = "PriceClass_100"

  origin {
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_id                = "site-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }
  origin {
    domain_name = trimprefix(aws_apigatewayv2_api.http.api_endpoint, "https://")
    origin_id   = "http-api"
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id           = "site-s3"
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cached_methods             = ["GET", "HEAD", "OPTIONS"]
    cache_policy_id            = aws_cloudfront_cache_policy.site.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id
    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.spa_rewrite.arn
    }
  }

  ordered_cache_behavior {
    path_pattern               = "/api/*"
    target_origin_id           = "http-api"
    viewer_protocol_policy     = "https-only"
    allowed_methods            = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods             = ["GET", "HEAD", "OPTIONS"]
    cache_policy_id            = aws_cloudfront_cache_policy.api.id
    origin_request_policy_id   = aws_cloudfront_origin_request_policy.api.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id
  }

  restrictions {
    geo_restriction { restriction_type = "none" }
  }
  viewer_certificate { cloudfront_default_certificate = true }

  depends_on = [aws_cloudwatch_log_group.api]
}

resource "aws_s3_bucket_policy" "site_cloudfront" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowReadFromPortfolioDistribution"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.site.arn}/*"
      Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.site.arn } }
    }]
  })
  depends_on = [aws_s3_bucket_public_access_block.site]
}
