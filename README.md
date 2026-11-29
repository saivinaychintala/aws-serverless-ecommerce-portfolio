# AWS Serverless E-Commerce Portfolio Reference

An educational, production-inspired reference project for an event-driven e-commerce demo on AWS. It demonstrates Terraform, a private S3/CloudFront frontend, API Gateway, Lambda, Cognito, DynamoDB, EventBridge, SQS, GitHub Actions OIDC, and operational teardown.

This repository is a portfolio reference. It is not a production certification or a payment system. It uses seeded sample products and mock payment outcomes. Do not enter real customer data or payment details. The default deployment is intended to be temporary and destroyed after a demo.

**Current mode: $0 local demo.** The project has not created AWS resources. Live AWS deployment can incur charges and is blocked unless an explicit cost-acknowledgment variable is set. A free tier or a budget alert cannot guarantee a zero-dollar bill.

## Architecture

```mermaid
flowchart LR
  U[Customer browser] --> CF[CloudFront]
  CF -->|Static assets| S3[S3 private origin with OAC]
  CF -->|/api/*| APIGW[API Gateway HTTP API]
  APIGW -->|Public catalog| P[Products Lambda]
  APIGW -->|Cognito JWT| C[Cart and orders Lambdas]
  COG[Cognito User Pool] -. signs in .-> U
  P --> PRODUCTS[(DynamoDB Products)]
  C --> CART[(DynamoDB Carts)]
  C --> ORDERS[(DynamoDB Orders)]
  C --> OUTBOX[(DynamoDB Outbox stream)]
  OUTBOX --> RELAY[Outbox relay Lambda]
  RELAY --> BUS[EventBridge]
  BUS --> Q[SQS fulfillment queue]
  Q --> F[Fulfillment Lambda]
  F --> ORDERS
  APIGW --> CW[CloudWatch logs]
  P --> CW
  C --> CW
  F --> CW
```

Checkout writes the order, idempotency record, and outbox event in one DynamoDB transaction. A stream-triggered relay publishes `OrderPlaced` to EventBridge, which routes it to SQS. The fulfillment Lambda updates the order idempotently; SQS retries failures and sends exhausted messages to a dead-letter queue.

## Default Stack

| Area | Default implementation |
|---|---|
| Frontend | React and Vite, built to a private S3 bucket and served through CloudFront OAC |
| API | API Gateway HTTP API routes `/api/products`, `/api/cart`, and `/api/orders` |
| Identity | Cognito User Pool; catalog browsing is public, cart and order routes require a JWT |
| Compute | Node.js 24 Lambda functions with separate execution roles |
| Data | DynamoDB products, carts, orders, and outbox tables; product categories use a GSI |
| Events | DynamoDB Streams, EventBridge, SQS, and an SQS dead-letter queue |
| Delivery | GitHub Actions checks pull requests without AWS credentials; a manually dispatched, environment-approved workflow deploys application artifacts through OIDC |
| Monitoring | CloudWatch logs with short retention and an AWS monthly budget alert |

Managed OpenSearch, Aurora Serverless, Fargate, and WAF are documented as future extensions. They are not deployed by the default stack because they add cost and networking complexity. The baseline uses DynamoDB category filtering rather than claiming full-text search.

## Repository Layout

```text
.
├── .github/workflows/       # Credential-free CI and approved OIDC app deploy
├── frontend/                # React/Vite storefront and Cognito sign-in
├── services/api/            # Lambda handlers, domain logic, seed data, tests
├── docs/                    # Cost-aware extension guide and Checkov exception rationale
├── terraform/account-baseline/ # Account-level monthly budget alert, retained after teardown
├── terraform/bootstrap/     # Temporary versioned S3 state bucket
├── terraform/environments/dev/ # Demo tables, functions, API, Cognito, events, CDN
├── scripts/                 # Deploy, seed, and guarded teardown helpers
└── tests/integration/       # Manual live-stack smoke-test guide
```

## Before You Deploy

1. Create a dedicated AWS account for this portfolio. You must enter billing details and accept AWS's account terms yourself. Enable MFA on the root user, do not create root access keys, and use an MFA-protected administrative role or IAM Identity Center for the initial local Terraform bootstrap.
2. The default region is `ap-south-1` (Mumbai). AWS's [regional services table](https://aws.amazon.com/about-aws/global-infrastructure/regional-product-services/) lists API Gateway, Cognito, Lambda, DynamoDB, EventBridge, SQS, S3, and CloudWatch for Mumbai. CloudFront is global. Check the table and new-account service quotas again before deployment.
3. Create the public GitHub repository `saivinaychintala/aws-serverless-ecommerce-portfolio` and push this sanitized project. Protect `main` with successful CI checks. Create a `dev` environment that requires a reviewer and allows deployments from `main` only.
4. Copy all three `terraform.tfvars.example` files to `terraform.tfvars`. Set the account-baseline alert email, use `ap-south-1` and the project name in the bootstrap root, and set `github_repository = "saivinaychintala/aws-serverless-ecommerce-portfolio"` in the dev root. Keep all generated state and `.tfvars` files local.
5. The account-baseline root creates a `$1/month` AWS Budget with actual-cost alerts at 80% and 100%. These are notifications, not a spend cap. Configure these values before deploying and confirm that budget emails arrive.
6. Set the GitHub `dev` environment variables `AWS_ROLE_ARN`, `AWS_REGION`, `SITE_BUCKET_NAME`, `CLOUDFRONT_DISTRIBUTION_ID`, `COGNITO_USER_POOL_ID`, and `COGNITO_CLIENT_ID` from Terraform outputs. The OIDC trust is limited to this repository's `dev` environment. No AWS access keys belong in GitHub.

Never place AWS credentials, Terraform state, `.tfvars`, or build artifacts in Git. The `.gitignore` excludes these files. Pull request workflows do not receive AWS credentials, including pull requests from forks.

## Local Checks

Requirements: Node.js 24, npm 10 or newer, Terraform 1.10 or newer, TFLint 0.66.0, Checkov 3.4.11, and AWS CLI v2 for deployment commands. AWS lists [`nodejs24.x` as a supported Lambda runtime](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html).

### Run the local demo with no AWS calls

This path simulates sign-in, stores the cart and order in browser local storage, and marks mock fulfillment complete after a short delay. It does not contact AWS or create cloud resources.

```bash
VITE_LOCAL_DEMO=true npm run dev --workspace frontend
```

Use a placeholder email such as `shopper@example.test` and any dummy password of at least eight characters. The local demo is enabled only in Vite development mode.

```bash
npm ci
npm test
npm run typecheck
npm run build
terraform fmt -check -recursive
for directory in terraform/account-baseline terraform/bootstrap terraform/environments/dev; do
  terraform -chdir="$directory" init -backend=false -input=false
  terraform -chdir="$directory" validate
done
tflint --recursive --no-color
checkov --directory terraform --framework terraform --compact --quiet
```

The temporary dev state bucket uses Terraform's native S3 lockfile. DynamoDB-based Terraform state locking is not used. Account-baseline and bootstrap retain local Terraform state in their ignored directories; keep those local state files until you have finished managing the budget and tearing down the demo. Never commit any Terraform state.

## Live AWS deployment (can incur charges)

The live stack is not deployed in the current $0-cost mode. The deploy script stops before contacting AWS unless `ALLOW_BILLABLE_AWS_DEPLOYMENT=I_ACCEPT_POSSIBLE_AWS_CHARGES` is set. GitHub deployments are also skipped unless the `dev` environment variable `AWS_BILLABLE_DEPLOYMENT_ENABLED` is set to `true`. Do not set either value if a $0 limit is required. The AWS Budget is only an alert, not a hard cap.

Run these from the repository root after signing in with the administrative AWS role:

```bash
export ALLOW_BILLABLE_AWS_DEPLOYMENT=I_ACCEPT_POSSIBLE_AWS_CHARGES
./scripts/deploy-dev.sh
./scripts/seed-catalog.sh
```

Open the CloudFront URL printed by the deploy script. Cognito self-registration is disabled. Create an administrator-managed test user with an email address you control; Cognito sends a temporary password, and the storefront prompts the user to choose a new password at first sign-in. For example:

```bash
aws cognito-idp admin-create-user \
  --user-pool-id "$(terraform -chdir=terraform/environments/dev output -raw user_pool_id)" \
  --username "test@example.com" \
  --user-attributes Name=email,Value=test@example.com \
  --desired-delivery-mediums EMAIL \
  --region "$AWS_REGION"
```

Use an inbox you control and test data only. Browse products, add items to the cart, and place a mock order. The app does not charge a card or call a payment provider.

The GitHub deployment workflow updates Lambda code and frontend assets only; infrastructure changes remain a reviewed Terraform operation. Set all six GitHub environment variables listed above and `AWS_BILLABLE_DEPLOYMENT_ENABLED=true` only if possible AWS charges are acceptable, then use **Actions → Deploy dev → Run workflow** from `main`. The `dev` environment must require approval and restrict deployment branches to `main`.

## Teardown

The teardown script only targets the named `dev` Terraform environment and asks you to type `DESTROY dev`. It empties the project-owned frontend bucket, destroys the application stack, then removes the temporary Terraform state bucket. It does not close the AWS account or delete the GitHub repository.

```bash
./scripts/destroy-dev.sh
```

AWS Budgets sends alerts; it does not stop charges or enforce a hard spending limit. Review Cost Explorer after teardown and verify that no portfolio resources remain. Costs can accrue while the demo is deployed, and this project cannot guarantee a zero-dollar bill.

## Tests and Operational Scenarios

- Unit tests cover order validation, server-side totals, idempotency record construction, event shape, and repeat fulfillment.
- The live smoke test covers Cognito sign-in, catalog read, cart update, mock checkout, event-driven fulfillment, and order retrieval.
- For resilience checks, publish the same `OrderPlaced` event twice for an existing order and verify the `fulfilledAt` timestamp remains unchanged. Send a deliberately invalid test message to the fulfillment queue and verify that SQS redrives it to the DLQ after three receives; teardown removes these test messages with the queues.
- Review GitHub Actions permissions and confirm a forked pull request cannot assume the AWS role.
- Run teardown and verify the stack and temporary state backend are absent in the selected region.

## Scope and Limitations

- Authentication is a demo Cognito User Pool; it is not a complete account recovery or fraud-prevention design.
- Payment is simulated and inventory is illustrative. The project does not process payments, store payment credentials, or accept customer PII.
- DynamoDB category filtering is suitable for the seeded demo catalog. Add a separately cost-reviewed search service for full-text search.
- OpenSearch, Aurora, Fargate, and WAF are design options only; see [optional extensions](docs/optional-extensions.md). They are not provisioned in the default stack.
- Checkov exceptions are narrow and documented in [security exceptions](docs/security-exceptions.md).
- A successful Terraform apply is not a production readiness assessment.

## References

- [AWS services by Region](https://aws.amazon.com/about-aws/global-infrastructure/regional-product-services/)
- [AWS Lambda supported runtimes](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html)
- [Terraform S3 backend and native lockfile](https://developer.hashicorp.com/terraform/language/backend/s3)
