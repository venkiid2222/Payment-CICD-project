# 📖 Payment Service — Incident Runbook

**Author:** Venkatesh Nagelli 
**Last Updated:** 2025  
**On-Call Slack:** `#payments-oncall`

---

## 🚨 Severity Definitions

| Severity | Definition | Response Time | Escalate After |
|----------|-----------|---------------|----------------|
| P1 — Critical | Production down, data loss, all payments failing | 5 minutes | 15 min |
| P2 — High | Degraded payment processing, SLO breach | 15 minutes | 30 min |
| P3 — Medium | Non-critical feature broken, no customer impact | 1 hour | 4 hours |
| P4 — Low | Cosmetic issue, minor alert | Next business day | — |

---

## 🔥 P1: Payment Service Down

### Symptoms
- All `/api/v1/payments/*` endpoints returning 5xx
- Error rate > 5% in Grafana dashboard
- PagerDuty alert: `PaymentServiceHighErrorRate`

### Step-by-Step Response

**Step 1: Verify the incident (2 min)**
```bash
# Check pod status
kubectl get pods -n payments-prod -l app.kubernetes.io/name=payment-service

# Check recent events
kubectl get events -n payments-prod --sort-by='.lastTimestamp' | tail -20

# Quick latency check
curl -s https://payment.hcl-internal.com/actuator/health | jq .
```

**Step 2: Check recent deployments (2 min)**
```bash
# Was there a recent deploy?
kubectl rollout history deployment/payment-service -n payments-prod

# Check Argo Rollout status
kubectl argo rollouts status payment-service -n payments-prod
```

**Step 3: Rollback if deployment-related (5 min)**
```bash
# Option A: Argo Rollout undo (preferred)
kubectl argo rollouts undo payment-service -n payments-prod

# Option B: Emergency Helm rollback
helm rollback payment-service 0 \
  --namespace payments-prod \
  --wait \
  --timeout 5m

# Option C: Trigger Jenkins rollback pipeline (creates audit trail)
# Jenkins → payment-cicd-pipeline → Jenkinsfile.rollback
```

**Step 4: Verify recovery**
```bash
bash scripts/health-checks/smoke-test.sh prod
bash scripts/health-checks/slo-check.sh --env prod --window-minutes 5
```

**Step 5: Post-incident**
- Create JIRA ticket: `INC-XXXX`
- Write 5-Why RCA within 24 hours
- Post update in `#payments-oncall` Slack

---

## ⚡ P2: High Latency

### Symptoms
- Alert: `PaymentServiceHighLatencyP95` (p95 > 200ms)
- Alert: `PaymentServiceHighLatencyP99` (p99 > 500ms)

### Response Steps

```bash
# 1. Check which pods are slow
kubectl top pods -n payments-prod -l app.kubernetes.io/name=payment-service

# 2. Check database connection pool
kubectl exec -n payments-prod \
  $(kubectl get pod -n payments-prod -l app.kubernetes.io/name=payment-service -o name | head -1) \
  -- curl -s localhost:8080/actuator/metrics/hikaricp.connections.active

# 3. Check RDS metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name DatabaseConnections \
  --dimensions Name=DBInstanceIdentifier,Value=payment-prod-db \
  --start-time $(date -u -d '30 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 \
  --statistics Average

# 4. Check if HPA is scaling
kubectl get hpa -n payments-prod
kubectl describe hpa payment-service -n payments-prod

# 5. Force scale-up if needed
kubectl scale deployment payment-service \
  --replicas=8 \
  -n payments-prod
```

---

## 🔄 Canary Rollout Issues

### Abort a stuck canary
```bash
# Abort and roll back to stable
kubectl argo rollouts abort payment-service -n payments-prod
kubectl argo rollouts undo payment-service -n payments-prod

# Check rollout events
kubectl argo rollouts get rollout payment-service \
  -n payments-prod \
  --watch
```

---

## 📊 Key Dashboards

| Dashboard | URL |
|-----------|-----|
| Payment Service Overview | `https://grafana.hcl-internal.com/d/payment-service` |
| SLO Dashboard | `https://grafana.hcl-internal.com/d/payment-slo` |
| EKS Cluster | `https://grafana.hcl-internal.com/d/eks-cluster` |
| Argo Rollouts | `https://argocd.hcl-internal.com` |

---

## 📞 Escalation Contacts

| Role | Contact | When to Escalate |
|------|---------|-----------------|
| DevOps Lead | `@venkatesh-nagelli` | P1 not resolved in 15 min |
| Platform SRE | `#payments-sre` | Infrastructure issues |
| DB Admin | `#dba-oncall` | RDS issues |
| AWS Support | Case in AWS Console | AWS service outage |
