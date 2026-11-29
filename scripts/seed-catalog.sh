#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dev_dir="$repo_root/terraform/environments/dev"
region="${AWS_REGION:-ap-south-1}"

if [[ "${ALLOW_BILLABLE_AWS_DEPLOYMENT:-}" != "I_ACCEPT_POSSIBLE_AWS_CHARGES" ]]; then
  printf 'AWS catalog seeding is blocked to preserve the $0-cost mode; DynamoDB writes can incur charges.\n' >&2
  printf 'Only set ALLOW_BILLABLE_AWS_DEPLOYMENT=I_ACCEPT_POSSIBLE_AWS_CHARGES after accepting possible AWS charges.\n' >&2
  exit 2
fi

table_name="$(terraform -chdir="$dev_dir" output -raw products_table_name)"
PRODUCTS_TABLE="$table_name" AWS_REGION="$region" AWS_DEFAULT_REGION="$region" \
  node "$repo_root/services/api/scripts/seed-catalog.mjs"
