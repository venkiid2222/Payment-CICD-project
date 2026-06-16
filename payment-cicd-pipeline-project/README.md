# 🚀 Real-Time Payment CI/CD Pipeline

> **Production-grade end-to-end CI/CD pipeline for a real-time payment processing platform**  
> Built at HCL Technologies | AWS + Kubernetes | 10M+ daily transactions | 99.9% uptime

[![Pipeline Status](https://img.shields.io/badge/pipeline-passing-brightgreen)](https://github.com)
[![Terraform](https://img.shields.io/badge/terraform-1.6.x-7B42BC)](https://terraform.io)
[![Kubernetes](https://img.shields.io/badge/kubernetes-1.28-326CE5)](https://kubernetes.io)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

---

## 📋 Table of Contents
- [Architecture Overview](#architecture-overview)
- [Tech Stack](#tech-stack)
- [Repository Structure](#repository-structure)
- [Pipeline Stages](#pipeline-stages)
- [Infrastructure Setup](#infrastructure-setup)
- [Deployment Guide](#deployment-guide)
- [Monitoring & Observability](#monitoring--observability)
- [Security Controls](#security-controls)
- [Impact Metrics](#impact-metrics)

---

## 🏗️ Architecture Overview

```
Developer Push → GitHub → Jenkins Pipeline
                              │
              ┌───────────────┼───────────────────┐
              │               │                   │
           SAST            Build              Unit Tests
         (SonarQube)     (Maven/Docker)      (JUnit/Jest)
              │               │                   │
              └───────────────┼───────────────────┘
                              │
                       Artifactory
                      (Store Image)
                              │
              ┌───────────────┼───────────────────┐
              │               │                   │
             Dev             QA                  UAT
           (EKS)           (EKS)               (EKS)
              │               │                   │
              └───────────────┼───────────────────┘
                              │
                    Argo Rollouts (Canary)
                    5% → 25% → 50% → 100%
                              │
                         Production
                           (EKS)
                              │
                    Prometheus + Grafana
                    (SLO monitoring & alerts)
```

---

## 🛠️ Tech Stack

| Category | Tools |
|----------|-------|
| **CI/CD** | Jenkins, GitHub Actions, Argo Rollouts |
| **Containerization** | Docker, Amazon ECR |
| **Orchestration** | Kubernetes (Amazon EKS) |
| **IaC** | Terraform, Helm, Kustomize |
| **Artifact Management** | JFrog Artifactory |
| **Code Quality** | SonarQube, OWASP Dependency Check |
| **Monitoring** | Prometheus, Grafana, CloudWatch |
| **Security** | AWS SCPs, OPA Gatekeeper, Trivy |
| **Secrets** | AWS Secrets Manager |
| **Deployment Strategy** | Blue/Green, Canary (Argo Rollouts) |

---

## 📁 Repository Structure

```
payment-cicd-pipeline/
├── .github/
│   ├── workflows/                  # GitHub Actions workflows
│   │   ├── pr-validation.yml       # PR checks (lint, test, scan)
│   │   └── release.yml             # Release tagging workflow
│   └── ISSUE_TEMPLATE/             # Bug & feature templates
├── jenkins/
│   ├── shared-libs/vars/           # Jenkins shared library functions
│   │   ├── buildDocker.groovy      # Docker build helper
│   │   ├── deployHelm.groovy       # Helm deploy helper
│   │   ├── runSonarScan.groovy     # SonarQube scan helper
│   │   └── notifySlack.groovy      # Slack notification helper
│   └── pipelines/
│       ├── Jenkinsfile             # Main CI/CD pipeline
│       └── Jenkinsfile.rollback    # Emergency rollback pipeline
├── terraform/
│   ├── modules/
│   │   ├── eks/                    # EKS cluster module
│   │   ├── vpc/                    # VPC & networking module
│   │   ├── rds/                    # RDS PostgreSQL module
│   │   └── alb/                    # Application Load Balancer module
│   └── environments/
│       ├── dev/                    # Dev environment tfvars
│       ├── staging/                # Staging environment tfvars
│       └── prod/                   # Production environment tfvars
├── helm/
│   ├── payment-service/            # Payment service Helm chart
│   └── monitoring/                 # Prometheus/Grafana stack chart
├── kubernetes/
│   ├── base/                       # Base Kustomize manifests
│   └── overlays/                   # Per-environment overrides
├── scripts/
│   ├── health-checks/              # Service health validation scripts
│   ├── deploy/                     # Deployment helper scripts
│   └── rollback/                   # Emergency rollback scripts
├── monitoring/
│   ├── dashboards/                 # Grafana dashboard JSON
│   └── alerts/                     # Prometheus alert rules
├── tests/
│   ├── unit/                       # Unit test configs
│   ├── integration/                # Integration test configs
│   └── e2e/                        # End-to-end test configs
└── docs/
    ├── architecture.md             # Detailed architecture docs
    ├── runbook.md                  # Incident runbook
    └── onboarding.md               # Developer onboarding guide
```

---

## 🔄 Pipeline Stages

```
Stage 1: Checkout & Version   →  Git clone, set semantic version
Stage 2: SAST Scan            →  SonarQube quality gate (blocks on fail)
Stage 3: Dependency Scan      →  OWASP CVE check (blocks on CRITICAL)
Stage 4: Unit Tests           →  JUnit/Jest with coverage report
Stage 5: Build & Push         →  Docker build → Trivy scan → ECR push
Stage 6: Deploy Dev           →  Helm upgrade, smoke test
Stage 7: Integration Tests    →  API contract tests against Dev
Stage 8: Deploy QA            →  Helm upgrade, regression suite
Stage 9: Deploy UAT           →  Helm upgrade, approval gate
Stage 10: Production Canary   →  Argo Rollouts: 5%→25%→50%→100%
Stage 11: SLO Validation      →  Verify p95 latency < 200ms, error < 0.1%
Stage 12: Notify              →  Slack success/failure notification
```

---

## 🚀 Infrastructure Setup

### Prerequisites
```bash
# Install required tools
brew install terraform kubectl helm awscli
pip install boto3 pytest

# Configure AWS credentials
aws configure --profile payment-prod
```

### 1. Bootstrap Terraform State
```bash
cd terraform/environments/prod
terraform init
terraform plan -var-file="prod.tfvars"
terraform apply -var-file="prod.tfvars"
```

### 2. Configure EKS
```bash
aws eks update-kubeconfig \
  --name payment-prod-cluster \
  --region us-east-1 \
  --profile payment-prod
```

### 3. Install Helm Charts
```bash
# Install monitoring stack
helm upgrade --install monitoring ./helm/monitoring \
  --namespace monitoring \
  --create-namespace \
  -f helm/monitoring/values-prod.yaml

# Install Argo Rollouts
kubectl create namespace argo-rollouts
kubectl apply -n argo-rollouts \
  -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml
```

---

## 📊 Monitoring & Observability

**SLOs tracked in Grafana:**
- Transaction latency p95 < 200ms
- Transaction latency p99 < 500ms  
- Error rate < 0.1%
- Deployment frequency ≥ 10/week
- MTTR < 30 minutes

**Alert channels:** PagerDuty (P1/P2) + Slack (#payments-alerts)

---

## 🔒 Security Controls

- **SAST:** SonarQube quality gate on every PR
- **DAST:** OWASP ZAP on staging before production promotion
- **Container Scanning:** Trivy blocks CRITICAL CVEs
- **Secrets:** Zero hardcoded credentials; all via AWS Secrets Manager
- **RBAC:** Least-privilege IAM roles per environment
- **Governance:** AWS SCPs enforce guardrails across all accounts
- **Network:** Private subnets, NACLs, Security Groups, mTLS between services

---

## 📈 Impact Metrics

| Metric | Before | After | Improvement |
|--------|--------|-------|-------------|
| Release cycle time | 5 days | 2 days | **↓ 60%** |
| Deployment failures | ~15% | ~3% | **↓ 80%** |
| Artifact retrieval time | baseline | optimized | **↓ 35%** |
| Policy violations | baseline | controlled | **↓ 35%** |
| Audit readiness | manual | automated | **↑ 40%** |
| Pipeline availability | — | 99.9% | **✅** |

---

## 👤 Author

**Venkatesh Nagelli** — DevOps Engineer, HCL Technologies  
📧 venkatesh.nagelli@outlook.com | 📍 Pittsburgh, PA  
🏆 CKA | CKAD | Azure Administrator (AZ-104)
