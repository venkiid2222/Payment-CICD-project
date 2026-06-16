# ============================================================
#  Production Environment — Root Terraform Config
#  Author: Venkatesh Nagelli | HCL Technologies
# ============================================================

terraform {
  required_version = ">= 1.6.0"

  backend "s3" {
    bucket         = "payment-terraform-state-prod"
    key            = "prod/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "payment-terraform-lock"
    kms_key_id     = "alias/payment-terraform-state"
  }

  required_providers {
    aws        = { source = "hashicorp/aws";        version = "~> 5.0" }
    kubernetes = { source = "hashicorp/kubernetes";  version = "~> 2.23" }
    helm       = { source = "hashicorp/helm";        version = "~> 2.12" }
  }
}

provider "aws" {
  region  = var.aws_region
  profile = "payment-prod"

  default_tags {
    tags = {
      Project     = "payment-platform"
      Environment = "prod"
      ManagedBy   = "terraform"
      Owner       = "devops-hcl"
      CostCenter  = "payment-ops"
    }
  }
}

# ── VPC ───────────────────────────────────────────────────────
module "vpc" {
  source = "../../modules/vpc"

  name               = "payment-prod-vpc"
  cidr               = "10.0.0.0/16"
  azs                = ["us-east-1a", "us-east-1b", "us-east-1c"]
  private_subnets    = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  public_subnets     = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]
  enable_nat_gateway = true
  single_nat_gateway = false   # HA: one NAT per AZ in prod
  environment        = "prod"
  common_tags        = local.common_tags
}

# ── EKS ───────────────────────────────────────────────────────
module "eks" {
  source = "../../modules/eks"

  cluster_name             = "payment-prod-cluster"
  cluster_version          = "1.28"
  environment              = "prod"
  vpc_id                   = module.vpc.vpc_id
  vpc_cidr                 = module.vpc.vpc_cidr_block
  private_subnet_ids       = module.vpc.private_subnet_ids
  general_node_desired     = 4
  general_node_min         = 3
  general_node_max         = 20
  general_node_instance_types = ["m5.xlarge", "m5.2xlarge"]
  common_tags              = local.common_tags
}

# ── RDS PostgreSQL ────────────────────────────────────────────
module "rds" {
  source = "../../modules/rds"

  identifier        = "payment-prod-db"
  engine_version    = "15.4"
  instance_class    = "db.r6g.xlarge"
  allocated_storage = 200
  storage_encrypted = true
  multi_az          = true
  environment       = "prod"
  vpc_id            = module.vpc.vpc_id
  subnet_ids        = module.vpc.private_subnet_ids
  common_tags       = local.common_tags
}

# ── ALB ───────────────────────────────────────────────────────
module "alb" {
  source = "../../modules/alb"

  name            = "payment-prod-alb"
  vpc_id          = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  certificate_arn = var.acm_certificate_arn
  environment     = "prod"
  common_tags     = local.common_tags
}

# ── Locals ────────────────────────────────────────────────────
locals {
  common_tags = {
    Project    = "payment-platform"
    Env        = "prod"
    ManagedBy  = "terraform"
    Compliance = "PCI-DSS"
  }
}

# ── Outputs ───────────────────────────────────────────────────
output "cluster_name"     { value = module.eks.cluster_name }
output "cluster_endpoint" { value = module.eks.cluster_endpoint }
output "rds_endpoint"     { value = module.rds.endpoint }
output "alb_dns_name"     { value = module.alb.dns_name }
