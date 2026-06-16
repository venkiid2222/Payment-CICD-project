# ============================================================
#  Terraform Module: EKS — Variables
# ============================================================

variable "cluster_name"    { type = string }
variable "cluster_version" { type = string; default = "1.28" }
variable "environment"     { type = string }
variable "vpc_id"          { type = string }
variable "vpc_cidr"        { type = string }
variable "private_subnet_ids" { type = list(string) }

variable "general_node_instance_types" {
  type    = list(string)
  default = ["m5.large", "m5.xlarge"]
}
variable "general_node_desired" { type = number; default = 3 }
variable "general_node_min"     { type = number; default = 2 }
variable "general_node_max"     { type = number; default = 20 }

variable "common_tags" {
  type    = map(string)
  default = {}
}
