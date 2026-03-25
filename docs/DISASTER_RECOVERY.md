# Routemind Disaster Recovery Runbook

**RTO target:** 30 minutes (production down) / 4 hours (data loss scenario)
**RPO target:** 5 minutes (committed transactions), 15 minutes (GPS event buffer)

---

## 1. Failure Scenarios and Recovery Procedures

### 1.1 ECS Task Failures (Single Task Crash)

**Detection:** ECS service desired count mismatch alarm (CloudWatch), PagerDuty P2.

**Automatic recovery:** ECS replaces the task within 90 seconds (health check + ELB deregistration).

**Manual validation:**
```bash
# Check service event log
aws ecs describe-services \
  --cluster routemind-production-cluster \
  --services routemind-production-backend \
  --query 'services[0].events[:5]'

# Check recent CloudWatch logs for crash reason
aws logs tail /ecs/routemind-production/backend --since 10m
```

**No action required** unless the task repeatedly fails (circuit breaker trips → rollback).

---

### 1.2 ECS Service Complete Outage

**Detection:** ALB target group unhealthy alarm, PagerDuty P1.

**Steps:**
1. Check if circuit breaker rolled back to previous task definition:
   ```bash
   aws ecs describe-services \
     --cluster routemind-production-cluster \
     --services routemind-production-backend \
     --query 'services[0].{taskDef:taskDefinition,rollback:deployments}'
   ```
2. If rollback occurred, verify previous version is healthy, notify team.
3. If no rollback and tasks are failing:
   ```bash
   # Force new deployment with previous task definition revision
   aws ecs update-service \
     --cluster routemind-production-cluster \
     --service routemind-production-backend \
     --task-definition routemind-production-backend:PREV_REVISION \
     --force-new-deployment
   ```
4. If ECS infrastructure itself is impaired (AZ outage), proceed to 1.3.

---

### 1.3 AZ Outage (Partial AWS Failure)

**Detection:** AWS Health Dashboard notification, CloudWatch AZ-specific metrics.

**Automatic recovery:** ALB routes traffic to healthy AZs. ECS Fargate reschedules
tasks in healthy AZs (Multi-AZ subnets configured). RDS fails over to standby in
another AZ (Multi-AZ enabled in production, ~60 s failover).

**Manual monitoring:**
```bash
# Watch ECS task distribution across AZs
watch -n 10 "aws ecs list-tasks --cluster routemind-production-cluster \
  --service-name routemind-production-backend --query 'taskArns'"
```

**If RDS failover needed manually:**
```bash
aws rds reboot-db-instance \
  --db-instance-identifier routemind-production-postgres \
  --force-failover
# Failover completes in 60–120 s; DNS endpoint is updated automatically
```

---

### 1.4 RDS Complete Failure (Region-Level)

**RPO:** Up to 5 minutes (RDS automated backup point-in-time recovery) or
up to the last replication lag to the DR read replica.

**Steps:**

1. **Promote DR read replica** (us-west-2):
   ```bash
   aws rds promote-read-replica \
     --db-instance-identifier routemind-production-postgres-replica \
     --region us-west-2
   # Takes 5–15 minutes
   ```

2. **Update DATABASE_URL** in Secrets Manager (us-west-2 region):
   ```bash
   aws secretsmanager put-secret-value \
     --secret-id routemind-production/db/connection-string \
     --region us-west-2 \
     --secret-string '{"url":"ecto://routemind_app:PASS@NEW_ENDPOINT/routemind_production"}'
   ```

3. **Redeploy ECS** services in us-west-2 (Terraform apply with dr provider):
   ```bash
   cd infra/terraform
   terraform workspace select production-dr
   terraform apply -var-file=environments/production/terraform.tfvars \
     -var="aws_region=us-west-2"
   ```

4. **Update Route53 records** to point to us-west-2 ALB.

5. **Notify customers** of reduced capacity (DR region is single-AZ).

---

### 1.5 Redis (ElastiCache) Failure

**Impact:** Cache miss rate spikes to 100%; rate limiting fails open; PubSub events
are lost (GPS ingest writes to DB directly). API remains functional (cache-aside pattern).

**Detection:** ElastiCache CloudWatch alarm on `CacheHits` drop to 0, PagerDuty P2.

**Automatic recovery:** ElastiCache Multi-AZ automatic failover (60–120 s).

**During outage:**
- Rate limiting is disabled (fail-open). Consider blocking suspicious IPs at WAF.
- WebSocket clients receive stale vehicle positions. Expect increased GPS ingest load
  as clients poll more aggressively.
- Cache warmer will resume when Redis is healthy.

**Manual failover:**
```bash
aws elasticache failover-replication-group \
  --replication-group-id routemind-production-redis \
  --node-group-id 0001
```

---

### 1.6 GPS Event Data Loss (SQS DLQ Overflow)

**Detection:** `routemind-production-gps-ingest-dlq` ApproximateNumberOfMessages
CloudWatch alarm (> 1000 messages), PagerDuty P2.

**Impact:** GPS events that failed to process > 3 times are in the DLQ.
Vehicle positions may be stale. ETAs may be incorrect.

**Steps:**
1. Investigate DLQ messages:
   ```bash
   aws sqs receive-message \
     --queue-url https://sqs.us-east-1.amazonaws.com/123456789012/routemind-production-gps-ingest-dlq \
     --max-number-of-messages 10
   ```
2. Fix the root cause (bad message format, missing vehicle_id, etc.)
3. Replay messages from DLQ:
   ```bash
   # Use AWS SQS DLQ redrive (console or CLI)
   aws sqs start-message-move-task \
     --source-arn arn:aws:sqs:us-east-1:123456789012:routemind-production-gps-ingest-dlq \
     --destination-arn arn:aws:sqs:us-east-1:123456789012:routemind-production-gps-ingest \
     --max-number-of-messages-per-second 10
   ```
4. Monitor processing until DLQ is empty.

---

## 2. Backup Verification Schedule

| Backup Type              | Schedule          | Last Verified    | Owner     |
|--------------------------|-------------------|------------------|-----------|
| RDS automated snapshot   | Daily (03:00 UTC) | Monthly          | Platform  |
| RDS PITR restore         | Quarterly         | 2026-01-15       | Platform  |
| DR replica lag           | Continuous metric | —                | Automated |
| S3 ALB logs integrity    | Annual            | 2026-01-01       | Platform  |
| Secrets Manager rotation | Per-secret        | See SECURITY.md  | Security  |

**To test PITR restore:**
```bash
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier routemind-production-postgres \
  --target-db-instance-identifier routemind-production-pitr-test \
  --restore-time 2026-03-01T03:00:00Z
```
Restore to a separate instance (not in production VPC) and run data integrity checks.

---

## 3. Runbook Review

This runbook is reviewed quarterly by the Platform Engineering team.
Last reviewed: 2026-03-24. Next review: 2026-06-24.

Runbook owner: Platform Engineering (`#routemind-platform` Slack, `platform@routemind.io`)
