#!/usr/bin/env bash
# Order matters: delete workspaces + LoadBalancer + PVCs first, or EBS volumes / ENIs / NLB are orphaned and keep billing.
set -euo pipefail
cd "$(dirname "$0")/.."
echo "1) Delete all Coder workspaces first (UI or: coder delete <name> --yes)."
read -rp "Done? (yes/no) " a; [ "$a" = yes ] || exit 1
kubectl -n coder-workspaces delete vm --all --ignore-not-found --wait=true || true
kubectl -n coder-workspaces delete dv --all --ignore-not-found --wait=true || true
kubectl -n coder-workspaces delete pvc --all --ignore-not-found --wait=true || true
helm -n coder uninstall coder || true
kubectl -n coder delete svc --all --ignore-not-found || true
kubectl -n coder delete statefulset coder-db --ignore-not-found
kubectl -n coder delete pvc --all --ignore-not-found --wait=true || true
sleep 60   # let the NLB deregister
cd terraform && terraform destroy
