# NT548 — AWS ECS Microservices & Multi-Environment DevSecOps (Infrastructure)

![AWS](https://img.shields.io/badge/AWS-ap--southeast--2-232F3E?style=flat-square&logo=amazonaws&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-IaC_Modules-7B42BC?style=flat-square&logo=terraform&logoColor=white)
![Amazon ECS](https://img.shields.io/badge/Amazon_ECS-Fargate_%26_Spot-FF9900?style=flat-square&logo=amazonecs&logoColor=white)
![CodeDeploy](https://img.shields.io/badge/AWS_CodeDeploy-Blue%2FGreen-1D8102?style=flat-square)
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-OIDC_CI%2FCD-2088FF?style=flat-square&logo=githubactions&logoColor=white)
![OpenTelemetry](https://img.shields.io/badge/Observability-ADOT_%7C_X--Ray_%7C_CloudWatch-000000?style=flat-square&logo=opentelemetry&logoColor=white)

> **Phân tách Repository**
> - **Infrastructure (Repo hiện tại)**: [Jonnysilverfang/NT548](https://github.com/Jonnysilverfang/NT548)
> - **Application (Microservices)**: [Kien-devops/NT548-APP](https://github.com/Kien-devops/NT548-APP)
> - **Live Domain (PROD & Cookie-routed DEV)**: `https://devopsss.site` (AWS Account `352031151485`, Region `ap-southeast-2`)

Nền tảng microservices chạy trên **Amazon ECS Fargate**, quản lý hoàn toàn bằng **Terraform** (12 reusable modules) theo kiến trúc **3 môi trường (`shared`, `dev`, `prod`)**, triển khai tự động qua **GitHub Actions + AWS IAM OIDC** (không phụ thuộc AWS CodeBuild / CodePipeline).

<table>
  <tr>
    <td width="50%" align="center">
      <strong>Ứng dụng Live qua HTTPS (<code>https://devopsss.site</code>)</strong><br />
      <img src="./docs/evidence/16b-app-live-https-dashboard.png" alt="App Live HTTPS Dashboard" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>Shared ALB Resource Map — 8/8 Targets Healthy (PROD &amp; DEV)</strong><br />
      <img src="./docs/evidence/15b-alb-resource-map-healthy.jpg" alt="Shared ALB Resource Map Healthy" width="100%" />
    </td>
  </tr>
</table>

---

## Báo cáo môn học

- [Báo cáo PDF](docs/report/Bao-cao-NT548-DevSecOps-AWS.pdf)
- [Bộ nguồn Overleaf](docs/report/NT548-LaTeX-Overleaf.zip)
- [Thông tin nhóm và hướng dẫn chỉnh sửa LaTeX](docs/report/README.md)

---

## 1. So sánh Môi trường (`DEV` vs `PROD` trên cùng Shared ALB)

Cả **DEV** và **PROD** chạy song song trên cùng **Shared ALB (`nt548-shared-alb`)** với 3 listeners (`:443` HTTPS via ACM + Route 53, `:80` HTTP redirect → `:443`, `:8080` Test Listener cho CodeDeploy):

| Thành phần | Môi trường DEV | Môi trường PROD |
| :--- | :--- | :--- |
| **Compute & Capacity** | `FARGATE_SPOT` (`256 CPU / 512 MB`) | `FARGATE` On-Demand (`512 CPU / 1024 MB`) |
| **Observability Sidecar** | Không bật (tối ưu chi phí) | **ADOT Collector** sidecar (`nt548-prod-observability`) → X-Ray & CloudWatch EMF |
| **ALB Routing** | `Cookie: nt548-test=true` (Priority `10–13`) | Default HTTPS `:443` / HTTP `:80` (Priority `100–102`) |
| **Deployment Strategy** | ECS Rolling (`DEPLOY_MODE=ecs`) + **Auto `1 -> 0`** sau smoke test | **AWS CodeDeploy Blue/Green** (`nt548-prod-ecs`, 4 cặp TG `*-grn`, Lambda hook `:8080`, 5XX auto-rollback) |
| **Database (RDS MySQL)** | Schema `nt548_dev` trên `nt548-mysql` (`db.t4g.micro`, Private) | Schema `nt548` trên `nt548-mysql` (`db.t4g.micro`, Private) |
| **Logs & Monitoring** | CloudWatch Logs retention `7 ngày` | Retention `14 ngày` + **Lambda `nt548-log-archiver` → S3** + Dashboard & 29 Alarms → SNS |

---

## 2. Kiến trúc Tổng thể & CI/CD (GitHub Actions + AWS OIDC)

![NT548 AWS Architecture Diagram](./docs/diagram/nt548-architecture.png)

> File nguồn có thể chỉnh sửa trực tiếp trên draw.io: [`docs/diagram/nt548-architecture.drawio`](./docs/diagram/nt548-architecture.drawio)

<details>
<summary><strong>Xem sơ đồ luồng CI/CD chi tiết (ASCII)</strong></summary>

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
                     │                          │ 5. Scale 1 + Deploy │      │ 6. CodeDeploy Blue/Green │
                     │                          │ 6. Cookie SmokeTest │      │    (:8080 Hook + 5XX     │
                     │                          │ 7. Auto Scale -> 0  │      │     Auto-Rollback)       │
                     ▼                          └──────────┬──────────┘      └────────────┬─────────────┘
         Shared AWS Infrastructure ◄───────────────────────┴──────────────────────────────┘
         (VPC, RDS MySQL [nt548 + nt548_dev], 9 ECR Repos, IAM OIDC & Service Roles,
          Route53 + ACM [devopsss.site], Shared ALB [:80/:443/:8080], ECS Cluster: nt548-cluster)
                     │
                     ├──► Shared ALB (:443 HTTPS / :80 HTTP / :8080 Test)
                     │      ├─ Cookie: nt548-test=true (P10-13) ──► DEV ECS (Fargate Spot, 256/512)
                     │      └─ Default traffic (P100-102)       ──► PROD ECS (Blue/Green Target Groups)
                     │                                               └─ Lambda API Validator (:8080)
                     │
                     └──► ECS Fargate Tasks (PROD + ADOT Sidecar)
                            ├──► CloudWatch Logs ──► Lambda nt548-log-archiver ──► S3 Archive
                            └──► X-Ray & CloudWatch Dashboard / Alarms ──► SNS nt548-system-alerts
```

</details>

---

## 3. Chi tiết 3 Workflows CI/CD & Minh chứng Chạy thực tế

| Workflow | Repo & Branch | Quy trình chính | Approval & Security Gate |
| :--- | :--- | :--- | :--- |
| **`infra-pipeline.yml`** | `NT548` (`main`) | `detect-infra-changes.sh` → `fmt` / `checkov` / `validate` / `plan` → `apply` | Checkov SAST + SNS `nt548-prod-infra-approval` + GitHub Env `prod-infra` |
| **`dev-pipeline.yml`** | `NT548-APP` (`dev`) | `detect-changes.sh` → selective test/build/push DEV ECR → scale `0 -> 1` → cookie smoke test → auto `1 -> 0` | ECR Vulnerability Scan (`CRITICAL=0, HIGH=0`) |
| **`prod-app.yml`** | `NT548-APP` (`main`) | `detect-changes.sh` → selective test/build/push PROD ECR → `imagedefinitions-*.json` → CodeDeploy Blue/Green | ECR Scan (`C=0, H=0`) + SNS `nt548-prod-deployment-approval` + GitHub Env `prod-app` + Lambda `:8080` Hook |

<table>
  <tr>
    <td width="50%" align="center">
      <strong><code>infra-pipeline.yml</code> — Terraform Plan, Checkov &amp; Manual Approval Apply</strong><br />
      <img src="./docs/evidence/08-gha-infra-pipeline.png" alt="GHA Infra Pipeline" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong><code>dev-pipeline.yml</code> — Selective Build, Security Gate &amp; Auto Scale 1 → 0</strong><br />
      <img src="./docs/evidence/09-gha-dev-pipeline.png" alt="GHA DEV Pipeline" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong><code>prod-app.yml</code> — PROD ECR Scan &amp; Manual Approval Gate</strong><br />
      <img src="./docs/evidence/10-gha-prod-app-pipeline.png" alt="GHA PROD App Pipeline" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>AWS CodeDeploy Blue/Green (<code>nt548-prod-ecs</code> — 4/4 Succeeded)</strong><br />
      <img src="./docs/evidence/12-codedeploy-deployment-groups.jpg" alt="CodeDeploy Deployment Groups" width="100%" />
    </td>
  </tr>
</table>

---

## 4. Minh chứng Hạ tầng & Vận hành Thực tế (AWS Console)

### 4.1. Networking, Database, DNS, TLS & Shared ALB

<table>
  <tr>
    <td width="50%" align="center">
      <strong>VPC Resource Map (<code>NT548-vpc</code>, <code>10.0.0.0/16</code>, 2 AZs)</strong><br />
      <img src="./docs/evidence/01-vpc-resource-map.jpg" alt="VPC Resource Map" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>RDS MySQL (<code>nt548-mysql</code>, <code>db.t4g.micro</code>, Private)</strong><br />
      <img src="./docs/evidence/02-rds-mysql.jpg" alt="RDS MySQL" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Route 53 Hosted Zone (<code>devopsss.site</code> Alias → ALB)</strong><br />
      <img src="./docs/evidence/03-route53-devopsss-site.jpg" alt="Route53 Hosted Zone" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>AWS Certificate Manager (<code>devopsss.site</code> — Issued)</strong><br />
      <img src="./docs/evidence/03b-acm-certificate-devopsss-site.png" alt="ACM Certificate" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Shared ALB Listeners (<code>:80</code> Redirect, <code>:443</code> HTTPS, <code>:8080</code> Test)</strong><br />
      <img src="./docs/evidence/04a-alb-listeners.jpg" alt="ALB Listeners" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>Shared ALB Resource Map (Listeners → Rules → Target Groups)</strong><br />
      <img src="./docs/evidence/04b-alb-resource-map.jpg" alt="ALB Resource Map" width="100%" />
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <strong>12 Target Groups (4 DEV + 4 PROD Blue + 4 PROD Green)</strong><br />
      <img src="./docs/evidence/15a-alb-target-groups-list.jpg" alt="ALB Target Groups List" width="85%" />
    </td>
  </tr>
</table>

### 4.2. Compute (ECS Fargate + ADOT Sidecar) & Ứng dụng Live HTTPS

<table>
  <tr>
    <td width="50%" align="center">
      <strong>ECS Cluster <code>nt548-cluster</code> — 8/8 Services <code>1/1 Running</code></strong><br />
      <img src="./docs/evidence/14a-ecs-cluster-services-running.jpg" alt="ECS Cluster Services Running" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>ECS PROD Task — 2 Containers <code>Running</code> (App + ADOT Sidecar)</strong><br />
      <img src="./docs/evidence/14b-ecs-prod-task-adot-sidecar.png" alt="ECS PROD Task ADOT Sidecar" width="100%" />
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <strong>Trang đăng nhập HTTPS Live (<code>https://devopsss.site/login.html</code>)</strong><br />
      <img src="./docs/evidence/16a-app-live-https-login.jpg" alt="App Live HTTPS Login" width="85%" />
    </td>
  </tr>
</table>

### 4.3. Observability: CloudWatch, X-Ray Distributed Tracing & S3 Log Archive

<table>
  <tr>
    <td width="50%" align="center">
      <strong>CloudWatch Dashboard (<code>nt548-observability-dashboard</code>)</strong><br />
      <img src="./docs/evidence/17-cloudwatch-dashboard.jpg" alt="CloudWatch Dashboard" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>CloudWatch Alarms (29 Alarms <code>OK</code>, SNS Actions enabled)</strong><br />
      <img src="./docs/evidence/13-cloudwatch-alarms.jpg" alt="CloudWatch Alarms" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>X-Ray Trace Map (<code>user</code> / <code>product</code> / <code>order</code> → RDS &amp; Lambda)</strong><br />
      <img src="./docs/evidence/18c-xray-trace-map.png" alt="X-Ray Trace Map" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>CloudWatch / X-Ray Traces List (<code>200 OK</code>, <code>0.001s–0.002s</code>)</strong><br />
      <img src="./docs/evidence/18b-xray-traces-list.jpg" alt="X-Ray Traces List" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>X-Ray Query Refiners (<code>106 traces retrieved</code>)</strong><br />
      <img src="./docs/evidence/18a-xray-traces-nodes.jpg" alt="X-Ray Traces Nodes" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>S3 Log Archive (<code>logs/env=prod/</code> — 4 Services)</strong><br />
      <img src="./docs/evidence/19a-s3-log-archive-services.png" alt="S3 Log Archive Services" width="100%" />
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <strong>S3 Log Archive Objects (<code>year=2026/month=12/day=15/hour=12/*.jsonl.gz</code> từ Lambda <code>nt548-log-archiver</code>)</strong><br />
      <img src="./docs/evidence/19b-s3-log-archive-jsonl-gz.jpg" alt="S3 Log Archive JSONL GZ" width="85%" />
    </td>
  </tr>
</table>

### 4.4. Security: IAM OIDC, ECR, Secrets Manager, S3 & SNS

<table>
  <tr>
    <td width="50%" align="center">
      <strong>8 IAM Roles Least-Privilege (<code>nt548-*</code>)</strong><br />
      <img src="./docs/evidence/05a-iam-roles-overview.png" alt="IAM Roles Overview" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>9 Private ECR Repositories (Immutable Tags &amp; AES-256)</strong><br />
      <img src="./docs/evidence/06-ecr-repositories.jpg" alt="ECR Repositories" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>AWS Secrets Manager (<code>nt548/app-secrets</code> &amp; RDS Secret)</strong><br />
      <img src="./docs/evidence/07a-secrets-manager-overview.png" alt="Secrets Manager Overview" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>Amazon S3 Buckets (Terraform State, Artifacts, Logs Archive)</strong><br />
      <img src="./docs/evidence/07d-s3-buckets-overview.jpg" alt="S3 Buckets Overview" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>Amazon SNS Topics (<code>prod-infra</code>, <code>prod-deployment</code>, <code>system-alerts</code>)</strong><br />
      <img src="./docs/evidence/11a-sns-topics-overview.png" alt="SNS Topics Overview" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>Amazon SNS Subscription (<code>nt548-system-alerts</code> — Confirmed)</strong><br />
      <img src="./docs/evidence/11b-sns-system-alerts-subscription.png" alt="SNS System Alerts Subscription" width="100%" />
    </td>
  </tr>
</table>

<details>
<summary><strong>Chi tiết 8 IAM Role Policies &amp; 2 Secrets Manager Details (10 ảnh bổ sung)</strong></summary>

<table>
  <tr>
    <td width="50%" align="center">
      <strong><code>nt548-codedeploy-hook-lambda-role</code></strong><br />
      <img src="./docs/evidence/05b-iam-role-codedeploy-hook-lambda.png" alt="CodeDeploy Hook Lambda Role" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong><code>nt548-codedeploy-service-role</code></strong><br />
      <img src="./docs/evidence/05c-iam-role-codedeploy-service.png" alt="CodeDeploy Service Role" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong><code>nt548-ecs-task-execution-role</code></strong><br />
      <img src="./docs/evidence/05d-iam-role-ecs-task-execution.png" alt="ECS Task Execution Role" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong><code>nt548-ecs-task-role</code></strong><br />
      <img src="./docs/evidence/05e-iam-role-ecs-task.png" alt="ECS Task Role" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong><code>nt548-gha-dev-role</code> (OIDC)</strong><br />
      <img src="./docs/evidence/05f-iam-role-gha-dev.png" alt="GHA DEV Role" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong><code>nt548-gha-prod-app-role</code> (OIDC)</strong><br />
      <img src="./docs/evidence/05g-iam-role-gha-prod-app.png" alt="GHA PROD App Role" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong><code>nt548-gha-prod-infra-role</code> (OIDC)</strong><br />
      <img src="./docs/evidence/05h-iam-role-gha-prod-infra.png" alt="GHA PROD Infra Role" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong><code>nt548-log-archiver-role</code></strong><br />
      <img src="./docs/evidence/05i-iam-role-log-archiver.png" alt="Log Archiver Role" width="100%" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>RDS Managed Secret</strong><br />
      <img src="./docs/evidence/07b-secret-rds-managed.png" alt="RDS Managed Secret" width="100%" />
    </td>
    <td width="50%" align="center">
      <strong>Application Secret (<code>nt548/app-secrets</code>)</strong><br />
      <img src="./docs/evidence/07c-secret-app-secrets.png" alt="App Secrets" width="100%" />
    </td>
  </tr>
</table>

</details>

---

## 5. Cấu trúc Repository Hạ tầng (`NT548`)

```text
.
├── .github/workflows/
│   └── infra-pipeline.yml          # GitHub Actions CI/CD cho Terraform (Plan -> SNS/Approve -> Apply)
├── docs/
│   ├── diagram/                    # Sơ đồ kiến trúc AWS (.drawio, .png 2x, build.mjs)
│   ├── evidence/                   # 39 ảnh minh chứng AWS Console, CI/CD, Live HTTPS & Observability
│   └── van-dap/                    # Tài liệu báo cáo và ôn tập vấn đáp (NT548)
├── lambda/
│   ├── codedeploy_hook/            # Lambda kiểm thử API trên Test Listener (:8080) trước khi shift traffic
│   └── log_archiver/               # Lambda nén & lưu trữ CloudWatch Logs từ ECS sang S3
├── observability/                  # ADOT Collector config & Dockerfile (ECR nt548-prod-observability)
├── scripts/
│   ├── detect-infra-changes.sh     # Git diff change detection cho hạ tầng
│   ├── setup-new-account.sh        # Bootstrap AWS account mới (State S3, Secrets, tfvars)
│   ├── terraform-pipeline.sh       # Runner chuẩn hóa: fmt, checkov, validate, plan, apply
│   └── test-change-detection.sh    # Simulation test suite cho change detection
└── terraform/
    ├── bootstrap/                  # Remote-state S3 bucket cho từng AWS account
    ├── environments/
    │   ├── shared/                 # VPC, RDS MySQL, ACM, Route53, Shared ALB (:80/:443/:8080), 9 ECR repos, IAM OIDC & service roles, Artifacts S3
    │   ├── dev/                    # Persistent lightweight DEV (TG, Cookie Rules, 256/512 Spot ECS)
    │   └── prod/                   # PROD ECS (512/1024 + ADOT), CodeDeploy Blue/Green, Log Pipeline, Centralized Monitoring, 3 SNS Topics
    └── modules/                    # Reusable Terraform modules (acm, alb, codedeploy, ecr, ecs, iam, log-pipeline, monitoring, rds, route53, sns, vpc)
```

---

## 6. Hướng dẫn Chuyển đổi / Triển khai Terraform

### Trường hợp A: Chuyển đổi trên AWS Account đang chạy (từ CodeBuild/CodePipeline sang GitHub Actions)

> **Quan trọng về thứ tự `apply`**: Vì `dev` và `prod` cũ từng tham chiếu output `codebuild_*` và `codepipeline_*` từ `shared`, cần chạy theo thứ tự **`prod` → `dev` → `shared`** để gỡ tham chiếu cũ trước khi xóa IAM roles cũ:

```bash
export AWS_REGION="ap-southeast-2"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
STATE_BUCKET="nt548-terraform-state-${ACCOUNT_ID}"

# 1. Cập nhật PROD (gỡ CodeBuild/CodePipeline, giữ nguyên ECS PROD & SNS)
terraform -chdir=terraform/environments/prod init -reconfigure \
  -backend-config="bucket=${STATE_BUCKET}" -backend-config="region=${AWS_REGION}"
terraform -chdir=terraform/environments/prod apply

# 2. Cập nhật DEV (gỡ CodeBuild/CodePipeline/Lambda cũ)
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

## 7. Cấu hình GitHub Actions (1 lần sau khi Apply Terraform)

Lấy ARN của 3 IAM Roles từ `terraform -chdir=terraform/environments/shared output`:

- **Repository Variables trên `NT548`** (`Settings → Secrets and variables → Actions → Variables`):
  - `AWS_REGION`: `ap-southeast-2`
  - `AWS_PROD_INFRA_ROLE_ARN`: `<output gha_prod_infra_role_arn>`
- **Repository Variables trên `NT548-APP`**:
  - `AWS_REGION`: `ap-southeast-2`
  - `AWS_DEV_ROLE_ARN`: `<output gha_dev_role_arn>`
  - `AWS_PROD_APP_ROLE_ARN`: `<output gha_prod_app_role_arn>`
- **GitHub Environments (Manual Approval Gate)**:
  - Trên repo `NT548`: Tạo Environment **`prod-infra`** → bật **Required reviewers**.
  - Trên repo `NT548-APP`: Tạo Environment **`prod-app`** → bật **Required reviewers**.
  - Xác nhận email **Confirm subscription** từ AWS SNS cho cả 3 topic: `nt548-prod-infra-approval`, `nt548-prod-deployment-approval`, và `nt548-system-alerts`.

---

## 8. Verification

```bash
# Static validation
terraform fmt -check -recursive terraform
terraform -chdir=terraform/environments/shared init -backend=false && terraform -chdir=terraform/environments/shared validate
terraform -chdir=terraform/environments/dev init -backend=false && terraform -chdir=terraform/environments/dev validate
terraform -chdir=terraform/environments/prod init -backend=false && terraform -chdir=terraform/environments/prod validate
checkov --config-file .checkov.yml

# Kiểm tra song song PROD vs DEV trên Shared ALB (HTTPS custom domain hoặc HTTP ALB DNS)
ALB_DNS=$(terraform -chdir=terraform/environments/shared output -raw alb_dns_name)
curl -fsS "https://devopsss.site/health" || curl -fsS "http://${ALB_DNS}/health"                          # -> PROD
curl -fsS -H 'Cookie: nt548-test=true' "https://devopsss.site/health" || curl -fsS -H 'Cookie: nt548-test=true' "http://${ALB_DNS}/health"  # -> DEV
```

---

Project: **NT548 — DevOps Technologies and Applications**  
Default Region: **Asia Pacific (Sydney), `ap-southeast-2`**
