#!/bin/bash
# NT548 - bootstrap a separate deployment in the currently authenticated AWS account.
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-southeast-2}"
PROJECT_NAME="${PROJECT_NAME:-NT548}"
DOMAIN_NAME="${DOMAIN_NAME:-devopsss.site}"
APP_IMAGE_TAG="${APP_IMAGE_TAG:-bootstrap}"
GITHUB_APP_REPOSITORY="${GITHUB_APP_REPOSITORY:-Kien-devops/NT548-APP}"
DEV_DB_NAME="${DEV_DB_NAME:-nt548_dev}"

required_env=(GITHUB_REPOSITORY APPROVAL_EMAIL)
for name in "${required_env[@]}"; do
    if [ -z "${!name:-}" ]; then
        echo "ERROR: $name is required. See README.md -> Tái sử dụng trên AWS account khác."
        exit 1
    fi
done

for command_name in aws terraform python3 openssl; do
    command -v "$command_name" >/dev/null 2>&1 || {
        echo "ERROR: Required command not found: $command_name"
        exit 1
    }
done

echo "=================================================================="
echo "NT548 - NEW AWS ACCOUNT BOOTSTRAP (GitHub Actions + IAM OIDC)"
echo "=================================================================="

echo "[1/5] Verifying AWS identity"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
STATE_BUCKET="nt548-terraform-state-${ACCOUNT_ID}"
echo "Account: $ACCOUNT_ID | Region: $AWS_REGION"

echo "[2/5] Creating account-local Terraform state bucket"
terraform -chdir=terraform/bootstrap init -input=false
terraform -chdir=terraform/bootstrap apply -auto-approve -var="aws_region=$AWS_REGION"

read -r -a AVAILABILITY_ZONES <<< "$(aws ec2 describe-availability-zones \
    --region "$AWS_REGION" \
    --query 'sort_by(AvailabilityZones[?ZoneType==`availability-zone` && State==`available`], &ZoneName)[].ZoneName' \
    --output text)"
if [ "${#AVAILABILITY_ZONES[@]}" -lt 2 ]; then
    echo "ERROR: Region $AWS_REGION must expose at least two available standard Availability Zones."
    exit 1
fi
echo "Pinned Availability Zones: ${AVAILABILITY_ZONES[0]}, ${AVAILABILITY_ZONES[1]}"

echo "[3/5] Creating application secret when absent"
if ! aws secretsmanager describe-secret --secret-id "nt548/app-secrets" --region "$AWS_REGION" >/dev/null 2>&1; then
    JWT_SECRET="${NT548_JWT_SECRET:-$(openssl rand -hex 32)}"
    ADMIN_PASSWORD="${NT548_ADMIN_PASSWORD:-$(openssl rand -hex 16)}"
    SECRET_JSON=$(python3 -c 'import json,sys; print(json.dumps({"JWT_SECRET":sys.argv[1],"ADMIN_PASSWORD":sys.argv[2]}))' "$JWT_SECRET" "$ADMIN_PASSWORD")
    aws secretsmanager create-secret \
        --name "nt548/app-secrets" \
        --description "Application credentials for NT548 microservices" \
        --secret-string "$SECRET_JSON" \
        --region "$AWS_REGION" >/dev/null
    echo "Created nt548/app-secrets. Retrieve ADMIN_PASSWORD from Secrets Manager when needed."
else
    echo "Secret nt548/app-secrets already exists; leaving its value unchanged."
fi

echo "[4/5] Generating account-local Terraform variable files"
EXISTING_OIDC_ARN=$(aws iam list-open-id-connect-providers \
    --query "OpenIDConnectProviderList[?ends_with(Arn, ':oidc-provider/token.actions.githubusercontent.com')].Arn | [0]" \
    --output text 2>/dev/null || true)

if [ -n "$EXISTING_OIDC_ARN" ] && [ "$EXISTING_OIDC_ARN" != "None" ]; then
    echo "Detected existing GitHub OIDC provider: $EXISTING_OIDC_ARN"
    CREATE_OIDC_LINE="create_github_oidc_provider = false"
    OIDC_ARN_LINE="github_oidc_provider_arn    = \"$EXISTING_OIDC_ARN\""
else
    CREATE_OIDC_LINE="create_github_oidc_provider = true"
    OIDC_ARN_LINE='github_oidc_provider_arn    = ""'
fi

cat > terraform/environments/shared/terraform.tfvars <<EOF
aws_region                  = "$AWS_REGION"
project_name                = "$PROJECT_NAME"
domain_name                 = "$DOMAIN_NAME"
availability_zones          = ["${AVAILABILITY_ZONES[0]}", "${AVAILABILITY_ZONES[1]}"]
github_repository           = "$GITHUB_REPOSITORY"
github_app_repository       = "$GITHUB_APP_REPOSITORY"
$CREATE_OIDC_LINE
$OIDC_ARN_LINE
EOF

cat > terraform/environments/dev/terraform.tfvars <<EOF
aws_region            = "$AWS_REGION"
dev_db_name           = "$DEV_DB_NAME"
dev_cookie_value      = "nt548-test=true"
app_image_tag         = "$APP_IMAGE_TAG"
service_desired_count = 0
EOF

cat > terraform/environments/prod/terraform.tfvars <<EOF
aws_region            = "$AWS_REGION"
approval_email        = "$APPROVAL_EMAIL"
github_repository     = "$GITHUB_REPOSITORY"
github_app_repository = "$GITHUB_APP_REPOSITORY"
app_image_tag         = "$APP_IMAGE_TAG"
service_desired_count = 0
EOF

echo "[5/5] Bootstrap complete"
echo "State bucket: $STATE_BUCKET"
echo ""
echo "Deploy in this order on a fresh account (PROD creates nt548-cluster & /nt548/dev/* log groups):"
echo "  terraform -chdir=terraform/environments/shared init -reconfigure -backend-config=\"bucket=$STATE_BUCKET\" -backend-config=\"region=$AWS_REGION\""
echo "  terraform -chdir=terraform/environments/shared apply"
echo "  terraform -chdir=terraform/environments/prod init -reconfigure -backend-config=\"bucket=$STATE_BUCKET\" -backend-config=\"region=$AWS_REGION\""
echo "  terraform -chdir=terraform/environments/prod apply"
echo "  terraform -chdir=terraform/environments/dev init -reconfigure -backend-config=\"bucket=$STATE_BUCKET\" -backend-config=\"region=$AWS_REGION\""
echo "  terraform -chdir=terraform/environments/dev apply"
echo ""
echo "One-time DB setup on shared RDS:"
echo "  CREATE DATABASE IF NOT EXISTS $DEV_DB_NAME CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
echo ""
echo "GitHub Actions setup:"
echo "  1. NT548 repo variables    : AWS_REGION=$AWS_REGION, AWS_PROD_INFRA_ROLE_ARN=<shared output>"
echo "  2. NT548-APP repo variables: AWS_REGION=$AWS_REGION, AWS_DEV_ROLE_ARN=<shared output>, AWS_PROD_APP_ROLE_ARN=<shared output>"
echo "  3. GitHub Environments     : prod-infra (NT548), prod-app (NT548-APP) with Required Reviewers"
echo "  4. After first DEV & PROD image builds, set service_desired_count=1 and apply dev/prod."
