// NT548 AWS ECS Fargate Microservices & DevSecOps Architecture — type "network".
import { writeFileSync } from "node:fs";
import { Diagram, group, grid, icon, box, phantom, renderTree } from "drawio-ai-kit";

const d = new Diagram("network");

const tree = phantom("root", "", { dir: "row", gap: 36, align: "center", header: 0, pad: 10 }, [
  icon("usr", "user", "Users / Browser\nhttps://devopsss.site"),
  group("cloud", "group_aws_cloud_alt", "AWS Cloud (Account 352031151485)", { dir: "col", gap: 16, align: "center" }, [
    group("region", "group_region", "ap-southeast-2 (Sydney)", { dir: "col", gap: 18, align: "center" }, [
      grid("edge_dns", null, "Edge DNS & TLS", { cols: 2, gap: 24, pad: 10 }, [
        icon("r53", "route_53", "Route 53\ndevopsss.site"),
        icon("acm", "certificate_manager_3", "ACM TLS 1.3\nIssued"),
      ]),
      phantom("mid", "", { dir: "row", gap: 28, align: "start", header: 0, pad: 0 }, [
        group("vpc", "group_vpc", "NT548-vpc (10.0.0.0/16)", { dir: "col", gap: 16, align: "center" }, [
          icon("alb", "application_load_balancer", "nt548-shared-alb\n:443 HTTPS | :80 | :8080 Test"),
          phantom("azs", "", { dir: "row", gap: 18, align: "start", header: 0, pad: 0 }, [
            group("az_a", "group_availability_zone", "ap-southeast-2a", { dir: "col", gap: 12 }, [
              group("sub_a", "group_subnet", "Public Subnet 2a", { dir: "col", gap: 14, align: "center" }, [
                grid("prod_ecs", null, "PROD ECS Fargate (512/1024 + ADOT)", { cols: 2, gap: 12, pad: 10 }, [
                  icon("p_fe", "ecs_service", "prod-frontend :80"),
                  icon("p_usr", "ecs_service", "prod-user :5001"),
                  icon("p_prd", "ecs_service", "prod-product :5002"),
                  icon("p_ord", "ecs_service", "prod-order :5003"),
                ]),
                icon("rds", "rds_mysql_instance", "nt548-mysql (db.t4g.micro)\nnt548 & nt548_dev"),
              ]),
            ]),
            group("az_b", "group_availability_zone", "ap-southeast-2b", { dir: "col", gap: 12 }, [
              group("sub_b", "group_subnet", "Public Subnet 2b", { dir: "col", gap: 14, align: "center" }, [
                grid("dev_ecs", null, "DEV ECS Fargate Spot (256/512)", { cols: 2, gap: 12, pad: 10 }, [
                  icon("d_fe", "fargate", "dev-frontend :80"),
                  icon("d_usr", "fargate", "dev-user :5001"),
                  icon("d_prd", "fargate", "dev-product :5002"),
                  icon("d_ord", "fargate", "dev-order :5003"),
                ]),
                box("routing_note", "ALB Routing & Auto 1→0\n• PROD: Default :443 (P100–102)\n• DEV: Cookie nt548-test=true (P10–13)", { fill: "#F5F5F5", stroke: "#8C4FFF" }),
              ]),
            ]),
          ]),
        ]),
        phantom("platform", "", { dir: "col", gap: 16, align: "center", header: 0, pad: 0 }, [
          grid("delivery_sec", null, "Delivery, ECR & Security", { cols: 2, gap: 14, pad: 12 }, [
            icon("ecr", "ecr", "ECR (9 Repos)\nImmutable + Scan"),
            icon("cd", "codedeploy", "CodeDeploy\nBlue/Green PROD"),
            icon("lam_val", "lambda", "Lambda Validator\nTest :8080 Hook"),
            icon("iam", "identity_and_access_management", "IAM OIDC\n8 Least-Priv Roles"),
            icon("sm", "secrets_manager", "Secrets Manager\nApp & RDS Creds"),
          ]),
          grid("obs", null, "Observability, Logs & Alerts", { cols: 2, gap: 14, pad: 12 }, [
            icon("cw", "cloudwatch_2", "CloudWatch\nDashboard & 29 Alarms"),
            icon("xray", "xray", "X-Ray Traces\nADOT Sidecar"),
            icon("lam_log", "lambda", "Lambda Archiver\nLogs → S3 (.gz)"),
            icon("s3", "s3", "Amazon S3\nTF State & Logs"),
            icon("sns", "sns", "Amazon SNS\nApprovals & Alerts"),
          ]),
        ]),
      ]),
    ]),
  ]),
  grid("ext_cicd", null, "CI/CD & IaC", { cols: 1, gap: 20, pad: 14 }, [
    icon("gha", "github", "GitHub Actions\nInfra / DEV / PROD"),
    icon("tf", "terraform", "Terraform IaC\n12 Modules / 3 Envs"),
  ]),
]);

renderTree(d, tree, [40, 80]);
d.title("NT548 — AWS ECS Fargate Microservices & DevSecOps Architecture (ap-southeast-2)");

// Primary user & traffic flow (left -> VPC)
d.link("usr", "edge_dns", "HTTPS", { flow: true });
d.link("edge_dns", "alb", "TLS :443", { flow: true });
d.link("alb", "prod_ecs", "PROD (Default)", { flow: true });
d.link("alb", "dev_ecs", "DEV (Cookie)", { flow: true });
d.link("prod_ecs", "rds", "Read/Write", { badgePos: -0.4 });
d.link("dev_ecs", "rds", "nt548_dev", { dash: true });

// CI/CD, IaC & Delivery (right -> VPC, zero crossings)
d.link("gha", "delivery_sec", "OIDC Push & Deploy");
d.link("tf", "delivery_sec", "State & IAM", { dash: true });
d.link("delivery_sec", "vpc", "ECR Pull & Blue/Green", { dash: true });

// Observability & Alerting (VPC -> right -> SNS)
d.link("vpc", "obs", "ADOT Traces & Logs", { dash: true });
d.link("obs", "gha", "SNS Approval", { dash: true, dir: "LR", badgePos: -0.5 });

const res = d.validate();
console.log("VALIDATE:", JSON.stringify({ ok: res.ok, errors: res.errors, warnings: res.warnings, advice: res.audit.advice }));
writeFileSync(new URL("./nt548-architecture.drawio", import.meta.url), d.mxfile("NT548 AWS Architecture"));

// Self-check tail (added by `drawio-ai scaffold`): one run = build + validate + render + issues.
import { execFileSync as __exec } from "node:child_process";
const __cli = (a) => process.env.DRAWIO_AI_CLI
  ? __exec(process.execPath, [process.env.DRAWIO_AI_CLI, ...a], { encoding: "utf8" })
  : __exec("drawio-ai", a, { encoding: "utf8" });
const __f = new URL("./nt548-architecture.drawio", import.meta.url).pathname;
try {
  console.log(__cli(["render", __f, "--check", "-o", __f + ".png"]).trim());
} catch (e) { console.error("RENDER-SKIPPED:", String(e.message).split("\n")[0]); }
