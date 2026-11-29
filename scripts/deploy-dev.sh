#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
account_dir="$repo_root/terraform/account-baseline"
bootstrap_dir="$repo_root/terraform/bootstrap"
dev_dir="$repo_root/terraform/environments/dev"

if [[ "${ALLOW_BILLABLE_AWS_DEPLOYMENT:-}" != "I_ACCEPT_POSSIBLE_AWS_CHARGES" ]]; then
  printf 'AWS deployment is blocked to preserve the $0-cost mode. This stack can incur charges even if Free Tier applies.\n' >&2
  printf 'Only set ALLOW_BILLABLE_AWS_DEPLOYMENT=I_ACCEPT_POSSIBLE_AWS_CHARGES after accepting possible AWS charges.\n' >&2
  exit 2
fi

for command_name in aws terraform npm node; do
  command -v "$command_name" >/dev/null 2>&1 || {
    printf 'Required command is missing: %s\n' "$command_name" >&2
    exit 1
  }
done

for vars_file in "$account_dir/terraform.tfvars" "$bootstrap_dir/terraform.tfvars" "$dev_dir/terraform.tfvars"; do
  if [[ ! -f "$vars_file" ]]; then
    printf 'Copy the matching terraform.tfvars.example and configure it: %s\n' "$vars_file" >&2
    exit 1
  fi
done

export AWS_REGION="${AWS_REGION:-ap-south-1}"
export AWS_DEFAULT_REGION="$AWS_REGION"
export TF_VAR_region="$AWS_REGION"
account_id="$(aws sts get-caller-identity --query Account --output text)"
printf 'Deploying the dev demo to AWS account %s in %s.\n' "$account_id" "$AWS_REGION"
printf 'This stack is temporary and may incur charges while deployed.\n'

cd "$repo_root"
npm ci
npm test
npm run build --workspace services/api

terraform -chdir="$account_dir" init
terraform -chdir="$account_dir" validate
terraform -chdir="$account_dir" apply -var-file=terraform.tfvars

terraform -chdir="$bootstrap_dir" init
terraform -chdir="$bootstrap_dir" validate
terraform -chdir="$bootstrap_dir" apply -var-file=terraform.tfvars
state_bucket="$(terraform -chdir="$bootstrap_dir" output -raw state_bucket_name)"
cat > "$dev_dir/backend.generated.hcl" <<EOF
bucket       = "$state_bucket"
key          = "aws-serverless-ecommerce/dev/terraform.tfstate"
region       = "$AWS_REGION"
encrypt      = true
use_lockfile = true
EOF

terraform -chdir="$dev_dir" init -reconfigure -backend-config=backend.generated.hcl
terraform -chdir="$dev_dir" validate
terraform -chdir="$dev_dir" plan -var-file=terraform.tfvars
terraform -chdir="$dev_dir" apply -var-file=terraform.tfvars

site_bucket="$(terraform -chdir="$dev_dir" output -raw site_bucket_name)"
distribution_id="$(terraform -chdir="$dev_dir" output -raw cloudfront_distribution_id)"
pool_id="$(terraform -chdir="$dev_dir" output -raw user_pool_id)"
client_id="$(terraform -chdir="$dev_dir" output -raw user_pool_client_id)"
site_url="$(terraform -chdir="$dev_dir" output -raw cloudfront_url)"
cat > "$repo_root/frontend/.env.production" <<EOF
VITE_API_BASE_URL=/api
VITE_AWS_REGION=$AWS_REGION
VITE_COGNITO_USER_POOL_ID=$pool_id
VITE_COGNITO_CLIENT_ID=$client_id
EOF

npm run build --workspace frontend
aws s3 sync "$repo_root/frontend/dist/" "s3://$site_bucket/" --delete --region "$AWS_REGION"
aws cloudfront create-invalidation --distribution-id "$distribution_id" --paths '/*' >/dev/null
printf '\nDemo URL: %s\n' "$site_url"
printf 'When finished, run: ./scripts/destroy-dev.sh\n'
