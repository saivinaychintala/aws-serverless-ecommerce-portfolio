#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bootstrap_dir="$repo_root/terraform/bootstrap"
dev_dir="$repo_root/terraform/environments/dev"
region="${AWS_REGION:-ap-south-1}"

for command_name in aws terraform; do
  command -v "$command_name" >/dev/null 2>&1 || {
    printf 'Required command is missing: %s\n' "$command_name" >&2
    exit 1
  }
done

if [[ ! -f "$dev_dir/backend.generated.hcl" ]]; then
  printf 'No generated dev backend config found; refusing to destroy.\n' >&2
  exit 1
fi

target_account="$(terraform -chdir="$dev_dir" output -raw account_id)"
current_account="$(aws sts get-caller-identity --query Account --output text)"
if [[ "$target_account" != "$current_account" ]]; then
  printf 'AWS account mismatch. Terraform state is for %s; current session is %s.\n' "$target_account" "$current_account" >&2
  exit 1
fi

printf 'This removes the dev application and temporary Terraform state from account %s in %s.\n' "$target_account" "$region"
read -r -p 'Type DESTROY dev to continue: ' confirmation
if [[ "$confirmation" != "DESTROY dev" ]]; then
  printf 'Cancelled.\n'
  exit 0
fi

site_bucket="$(terraform -chdir="$dev_dir" output -raw site_bucket_name)"
case "$site_bucket" in
  serverless-ecommerce-portfolio-site-*) ;;
  *) printf 'Unexpected site bucket name; refusing to empty %s.\n' "$site_bucket" >&2; exit 1 ;;
esac

aws s3 rm "s3://$site_bucket/" --recursive --region "$region"
terraform -chdir="$dev_dir" destroy -var-file=terraform.tfvars
terraform -chdir="$bootstrap_dir" destroy -var-file=terraform.tfvars
rm -f "$dev_dir/backend.generated.hcl"
printf 'Dev stack and temporary Terraform state are removed. Account-level budget alert is retained.\n'
