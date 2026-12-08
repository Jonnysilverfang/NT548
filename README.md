# NT548 — AWS ECS Microservices & Multi-Environment DevSecOps (Infrastructure)

> 📌 **Phân tách Repository**:
> - **Repository Hạ tầng (Infra)**: [Jonnysilverfang/NT548](https://github.com/Jonnysilverfang/NT548) (Repository hiện tại)
> - **Repository Ứng dụng (Application)**: [Kien-devops/NT548-APP](https://github.com/Kien-devops/NT548-APP)

Nền tảng microservices chạy trên **Amazon ECS Fargate**, quản lý bằng **Terraform** theo kiến trúc **3 môi trường đầy đủ (`shared`, `dev`, `prod`)**, triển khai tự động qua **GitHub Actions + AWS IAM OIDC** (không phụ thuộc AWS CodeBuild / CodePipeline).

- **DEV** và **PROD** chạy **song song trên cùng 1 Shared ALB (`nt548-shared-alb`)**:
  - **DEV**: Mô hình tối ưu chi phí (`FARGATE_SPOT`, `256 CPU / 512 MB`, không ADOT sidecar, log retention 7 ngày, database riêng `nt548_dev`), định tuyến qua header `Cookie: nt548-test=true` (ALB Priority `10–13`).
  - **PROD**: Mô hình đầy đủ (`FARGATE` On-Demand, `512 CPU / 1024 MB` cho backend + ADOT Collector sidecar → X-Ray & CloudWatch EMF, log retention 14 ngày, database `nt548`), định tuyến mặc định trên port `:80` (ALB Priority `100–102`).

---

## Kiến trúc 3 Môi trường & GitHub Actions + AWS OIDC

```text
                                     Developer
                                         │
                 ┌───────────────────────┴───────────────────────┐
                 │ git push (Infra)                              │ git push (App)
                 ▼                                               ▼
       Repo Infra: NT548                                Repo App: NT548-APP
    (Jonnysilverfang/NT548)                           (Kien-devops/NT548-APP)
                 │                                               │
                 │ branch main                                   ├──────────────────────────────┐
                 ▼                                               │ branch dev                   │ branch main
      GitHub Actions (OIDC)                                      ▼                              ▼
    .github/workflows/infra-pipeline.yml            GitHub Actions (OIDC)          GitHub Actions (OIDC)
   ┌────────────────────────────────────┐        .github/workflows/             .github/workflows/
   │ 1. detect-infra-changes.sh         │          dev-pipeline.yml               prod-app.yml
   │ 2. Terraform fmt/validate/Checkov  │       ┌─────────────────────┐      ┌──────────────────────────┐
   │ 3. Terraform Plan (DEV & PROD)     │       │ 1. Change Detection │      │ 1. Change Detection      │
   │ 4. SNS Email + Env Approval        │       │ 2. Selective Test   │      │ 2. Selective Test        │
   │ 5. Terraform Apply (tfplan)        │       │ 3. Build & Push DEV │      │ 3. Build & Push PROD ECR │
   └─────────────────┬──────────────────┘       │ 4. Security Gate    │      │ 4. ECR Scan (C=0, H=0)   │
                     │                          │    (ECR C=0, H=0)   │      │ 5. SNS Email + Env Gate  │
                     │                          │ 5. Selective DEV    │      │ 6. Selective Parallel    │
                     │                          │    Rolling Deploy   │      │    PROD Rolling Deploy   │
                     │                          │ 6. Cookie SmokeTest │      └────────────┬─────────────┘
                     ▼                          └──────────┬──────────┘                   │
         Shared AWS Infrastructure ◄───────────────────────┴──────────────────────────────┘
         (VPC, RDS MySQL [nt548 + nt548_dev], ECR, IAM OIDC, Shared ALB, ECS Cluster: nt548-cluster)
                     │
                     ├──► Shared ALB (HTTP :80)
                     │      ├─ Cookie: nt548-test=true (P10-13) ──► DEV ECS (Fargate Spot, 256/512)
                     │      └─ Default traffic (P100-102)       ──► PROD ECS (Fargate, 512/1024 + ADOT)
                     │
                     └──► ECS Fargate Tasks ──► CloudWatch Logs & X-Ray / EMF
```

---

## Chi tiết 3 Workflows CI/CD

### 1. `infra-pipeline.yml` (Repo `NT548`, nhánh `main`)
1. `detect-infra-changes.sh`: Bỏ qua nếu chỉ sửa `*.md` / `docs/*`. Tự động nhận diện thay đổi ở `prod`, `dev`, `shared`, `modules/*`, `.github/workflows/*`.
2. `terraform-pipeline.sh fmt` & `checkov`: Kiểm tra định dạng HCL và quét bảo mật IaC (SAST).
3. `terraform-pipeline.sh validate/plan` cho các môi trường bị ảnh hưởng (`prod`, `dev`).
4. Gửi email thông báo qua **SNS Topic `nt548-prod-infra-approval`** kèm link GitHub Actions Run.
5. Chờ phê duyệt thủ công tại **GitHub Environment `prod-infra`** (Required Reviewers), sau đó chạy `terraform-pipeline.sh apply`.

### 2. `dev-pipeline.yml` (Repo `NT548-APP`, nhánh `dev`)
1. `detect-changes.sh`: Chỉ định chính xác service thay đổi (`frontend`, `user`, `product`, `order`, `database`).
2. Chạy unit tests, build Docker image với tag 7 ký tự commit SHA và push lên **DEV ECR** chỉ cho service thay đổi.
3. **Security Gate**: `check-service-scan.sh` kiểm tra ECR vulnerability scan bắt buộc `CRITICAL=0` và `HIGH=0`.
4. **Selective Parallel Rolling Deploy**: Chạy `ENVIRONMENT=dev scripts/prod-deploy.sh` cập nhật trực tiếp các service `nt548-dev-*` đang chạy song song.
5. **Cookie Smoke Test**: Chạy `scripts/dev-smoke-test.sh` kiểm tra `/health`, Login, Products, Orders qua `Cookie: nt548-test=true`.

### 3. `prod-app.yml` (Repo `NT548-APP`, nhánh `main`)
1. `detect-changes.sh` → selective unit tests → build & push **PROD ECR** → `check-service-scan.sh` (`C=0, H=0`).
2. Sinh `imagedefinitions-<service>.json` (giữ nguyên image URI đang chạy cho service không đổi).
3. Gửi email thông báo qua **SNS Topic `nt548-prod-deployment-approval`** kèm `SCAN_SUMMARY` và link GitHub Actions Run.
4. Chờ phê duyệt thủ công tại **GitHub Environment `prod-app`** (Required Reviewers), sau đó chạy `ENVIRONMENT=prod scripts/prod-deploy.sh`.

---

## Cấu trúc Repository Hạ tầng (NT548)

```text
.
├── .github/workflows/
│   └── infra-pipeline.yml          # GitHub Actions CI/CD cho Terraform (Plan -> SNS/Approve -> Apply)
├── observability/                  # ADOT Collector config & Dockerfile (dùng cho PROD sidecars)
├── scripts/
│   ├── detect-infra-changes.sh     # Git diff change detection cho hạ tầng
│   ├── setup-new-account.sh        # Bootstrap AWS account mới (State S3, Secrets, tfvars)
│   ├── terraform-pipeline.sh       # Runner chuẩn hóa: fmt, checkov, validate, plan, apply
│   └── test-change-detection.sh    # Simulation test suite cho change detection
└── terraform/
    ├── bootstrap/                  # Remote-state S3 bucket cho từng AWS account
    ├── environments/
    │   ├── shared/                 # VPC, RDS MySQL, Shared ALB, ECR (DEV+PROD), IAM OIDC Roles
    │   ├── dev/                    # Persistent lightweight DEV (TG, Cookie Rules, 256/512 Spot ECS)
    │   └── prod/                   # PROD ECS (512/1024 + ADOT) và SNS Approval Topics
    └── modules/                    # Reusable Terraform modules (alb, ecr, ecs, iam, vpc, rds, sns, acm, route53)
```

---

## Hướng dẫn Chuyển đổi / Triển khai Terraform

### Trường hợp A: Chuyển đổi trên AWS Account đang chạy (từ CodeBuild/CodePipeline sang GitHub Actions)

> ⚠️ **Quan trọng về thứ tự `apply`**: Vì `dev` và `prod` cũ đang tham chiếu output `codebuild_*` và `codepipeline_*` từ `shared`, cần chạy theo thứ tự **`prod` → `dev` → `shared` → `dev`** để gỡ tham chiếu cũ trước khi xóa IAM roles cũ:

```bash
export AWS_REGION="ap-southeast-2"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
STATE_BUCKET="nt548-terraform-state-${ACCOUNT_ID}"

# 1. Xóa CodeBuild/CodePipeline khỏi PROD (giữ nguyên ECS PROD & SNS)
terraform -chdir=terraform/environments/prod init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" -backend-config="region=${AWS_REGION}"
terraform -chdir=terraform/environments/prod apply

# 2. Xóa CodeBuild/CodePipeline/Lambda khỏi DEV
terraform -chdir=terraform/environments/dev init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" -backend-config="region=${AWS_REGION}"
terraform -chdir=terraform/environments/dev apply

# 3. Tạo GitHub OIDC Provider + 3 IAM Roles mới và xóa IAM Roles cũ ở SHARED
terraform -chdir=terraform/environments/shared init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" -backend-config="region=${AWS_REGION}"
terraform -chdir=terraform/environments/shared apply

# 4. Tạo database nt548_dev trên RDS (chạy 1 lần từ bastion/ECS task hoặc MySQL client)
# CREATE DATABASE IF NOT EXISTS nt548_dev CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

### Trường hợp B: Bootstrap trên AWS Account mới hoàn toàn

```bash
export AWS_REGION="ap-southeast-2"
export GITHUB_REPOSITORY="Jonnysilverfang/NT548"
export GITHUB_APP_REPOSITORY="Kien-devops/NT548-APP"
export APPROVAL_EMAIL="admin@kiendev.site"

bash scripts/setup-new-account.sh
```

Sau đó apply theo thứ tự: **`shared` → `prod` → `dev`** (vì `prod` tạo `nt548-cluster` và log groups `/nt548/dev/*`), tạo database `nt548_dev` trên RDS, chạy build DEV & PROD lần đầu để có image trong ECR, rồi nâng `service_desired_count = 1` và `apply` lại `dev` & `prod`.

---

## Cấu hình GitHub Actions (1 lần sau khi Apply Terraform)

Lấy ARN của 3 IAM Roles từ `terraform -chdir=terraform/environments/shared output`:

### 1. Repository Variables
- **Trên repo `NT548`** (`Settings → Secrets and variables → Actions → Variables`):
  - `AWS_REGION`: `ap-southeast-2`
  - `AWS_PROD_INFRA_ROLE_ARN`: `<output gha_prod_infra_role_arn>`
- **Trên repo `NT548-APP`** (`Settings → Secrets and variables → Actions → Variables`):
  - `AWS_REGION`: `ap-southeast-2`
  - `AWS_DEV_ROLE_ARN`: `<output gha_dev_role_arn>`
  - `AWS_PROD_APP_ROLE_ARN`: `<output gha_prod_app_role_arn>`

### 2. GitHub Environments (Manual Approval Gate)
- Trên repo `NT548`: Tạo Environment **`prod-infra`** → bật **Required reviewers** và thêm người duyệt.
- Trên repo `NT548-APP`: Tạo Environment **`prod-app`** → bật **Required reviewers** và thêm người duyệt.
- Xác nhận email **Confirm subscription** từ AWS SNS cho 2 topic `nt548-prod-infra-approval` và `nt548-prod-deployment-approval`.

---

## Verification

```bash
# Static validation
terraform fmt -check -recursive terraform
terraform -chdir=terraform/environments/shared init -backend=false && terraform -chdir=terraform/environments/shared validate
terraform -chdir=terraform/environments/dev init -backend=false && terraform -chdir=terraform/environments/dev validate
terraform -chdir=terraform/environments/prod init -backend=false && terraform -chdir=terraform/environments/prod validate
checkov --config-file .checkov.yml

# Kiểm tra song song PROD vs DEV trên cùng Shared ALB
ALB_DNS=$(terraform -chdir=terraform/environments/prod output -raw alb_dns_name)
curl -fsS "http://${ALB_DNS}/health"                                  # -> PROD
curl -fsS -H 'Cookie: nt548-test=true' "http://${ALB_DNS}/health"      # -> DEV
```

---

Project: **NT548 — DevOps Technologies and Applications**  
Default Region: **Asia Pacific (Sydney), `ap-southeast-2`**
