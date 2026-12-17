#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../terraform"
[ -f terraform.tfvars ] || cp terraform.tfvars.example terraform.tfvars
terraform init -upgrade
terraform validate
terraform apply
eval "$(terraform output -raw kubeconfig_command)"
kubectl get nodes -L workload
