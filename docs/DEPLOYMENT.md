# Routemind Deployment Runbook

## Overview

Routemind runs on AWS ECS Fargate with a PostgreSQL 15 (PostGIS) primary on RDS,
ElastiCache Redis 7, and SQS for GPS event ingestion. All infrastructure is managed
by Terraform in `infra/terraform/`.

---

## Prerequisites

- AWS CLI v2 configured with SSO: `aws sso login --profile routemind-prod`
- Terraform 1.7+ (`brew install terraform`)
- Docker 24+
- `jq`, `curl`
- GitHub Actions deployment access via OIDC (no long-lived AWS keys)

---

## Environments

| Environment | Branch     | ECS Cluster                      | API URL                          |
|-------------|------------|----------------------------------|----------------------------------|
| staging     | `main`     | `routemind-staging-cluster`      | https://api-staging.routemind.io |
| production  | `release/*`| `routemind-production-cluster`   | https://api.routemind.io         |

---

## Standard Deployment Flow

### 1. Merge to main → Staging auto-deploys

```bash
git push origin main
# GitHub Actions: build → staging migration → ECS deploy → smoke test
# Duration: ~8 minutes
```

### 2. Promote to production

```bash
git checkout -b release/v1.2.3
git push origin release/v1.2.3
# GitHub Actions: requires staging to be healthy, then manual approval gate
# Blue/green deploy via CodeDeploy (~12 minutes with traffic shifting)
```

Or trigger via GitHub Actions UI (workflow_dispatch):
- Environment: `production`
- Image tag: leave blank to use the staging SHA, or specify a specific tag

---

## Database Migrations

Migrations run automatically as part of the ECS deploy job via:

```bash
aws ecs run-task \
  --cluster routemind-production-cluster \
  --task-definition routemind-production-backend-migrate \
  --overrides '{"containerOverrides":[{"name":"backend","command":["bin/routemind","eval","Routemind.Release.migrate()"]}]}'
```

**Rules:**
- All migrations must be backward-compatible (additive-only in production)
- `CREATE INDEX CONCURRENTLY` — never drop the `CONCURRENTLY` keyword
- No column renames or type changes without a 3-phase deploy (add → dual-write → remove)
- Destructive migrations require a maintenance window ticket

---

## Rolling Back a Deployment

### Quick rollback (bad health check)

CodeDeploy automatically rolls back if the post-deploy health check fails. For
manual rollback:

```bash
# Find the previous task definition revision
aws ecs describe-services \
  --cluster routemind-production-cluster \
  --services routemind-production-backend \
  --query 'services[0].taskDefinition'

# Roll back to previous revision
aws ecs update-service \
  --cluster routemind-production-cluster \
  --service routemind-production-backend \
  --task-definition routemind-production-backend:PREVIOUS_REVISION \
  --force-new-deployment
```

### Migration rollback

Ecto migrations support `down/0`. To roll back the last migration:

```bash
aws ecs run-task \
  --cluster routemind-production-cluster \
  --task-definition routemind-production-backend-migrate \
  --overrides '{"containerOverrides":[{"name":"backend","command":["bin/routemind","eval","Routemind.Release.rollback(Routemind.Repo,1)"]}]}'
```

---

## Terraform Workflows

### Apply infrastructure changes

```bash
cd infra/terraform

# Staging
terraform workspace select staging
terraform plan -var-file=environments/staging/terraform.tfvars
terraform apply -var-file=environments/staging/terraform.tfvars

# Production (requires MFA/SSO elevation)
terraform workspace select production
terraform plan -var-file=environments/production/terraform.tfvars
# Review plan carefully — production has deletion_protection
terraform apply -var-file=environments/production/terraform.tfvars
```

### First-time bootstrap

```bash
# Create S3 state bucket and DynamoDB lock table (one-time, manual)
aws s3api create-bucket \
  --bucket routemind-terraform-state \
  --region us-east-1

aws dynamodb create-table \
  --table-name routemind-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST

# Seed Secrets Manager values before first apply
aws secretsmanager create-secret \
  --name routemind-production/guardian-secret \
  --secret-string "$(openssl rand -hex 64)"
```

---

## Health Checks

| Endpoint                           | Expected         | Used By          |
|------------------------------------|------------------|------------------|
| `GET /api/v1/readiness`            | `200 OK`         | ECS health check |
| `GET /api/v1/health`               | `200 {"ok":true}`| ALB target group |
| `GET /metrics` (internal port 9568)| Prometheus text  | PromEx / Grafana |

---

## Secrets Rotation

Secrets are stored in AWS Secrets Manager and rotated quarterly:

| Secret                              | Rotation     | Owner       |
|-------------------------------------|--------------|-------------|
| `guardian-secret`                   | 90 days      | Platform    |
| `db-password`                       | 90 days      | RDS Rotate  |
| `sentry-dsn`                        | On breach    | Security    |
| `mapbox-api-key`                    | Annual       | Frontend    |

Rotation procedure: see `docs/SECURITY.md` § Secret Rotation.

---

## On-call Contacts

- PagerDuty: `routemind-platform` service
- Slack: `#routemind-deploys` (deploy events auto-posted)
- Runbook owner: Platform Engineering
