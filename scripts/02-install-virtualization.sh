#!/usr/bin/env bash
# Installs gp3 StorageClass, KubeVirt, CDI and virtctl.
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl apply -f k8s/storage/gp3-storageclass.yaml
kubectl apply -f k8s/kubevirt/namespaces.yaml

# --- KubeVirt (operator + CR), documented install flow -----------------------
KV_VERSION="${KUBEVIRT_VERSION:-$(curl -fsSL https://storage.googleapis.com/kubevirt-prow/release/kubevirt/kubevirt/stable.txt)}"
echo "KubeVirt $KV_VERSION"
kubectl apply --server-side --force-conflicts -f "https://github.com/kubevirt/kubevirt/releases/download/${KV_VERSION}/kubevirt-operator.yaml"
kubectl apply --server-side --force-conflicts -f "https://github.com/kubevirt/kubevirt/releases/download/${KV_VERSION}/kubevirt-cr.yaml"
kubectl -n kubevirt patch kubevirt kubevirt --type merge --patch-file k8s/kubevirt/kubevirt-placement-patch.yaml
kubectl -n kubevirt wait kv kubevirt --for condition=Available --timeout=15m

# --- CDI --------------------------------------------------------------------
CDI_VERSION="${CDI_VERSION:-$(basename "$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/kubevirt/containerized-data-importer/releases/latest)")}"
echo "CDI $CDI_VERSION"
kubectl apply --server-side --force-conflicts -f "https://github.com/kubevirt/containerized-data-importer/releases/download/${CDI_VERSION}/cdi-operator.yaml"
kubectl apply --server-side --force-conflicts -f "https://github.com/kubevirt/containerized-data-importer/releases/download/${CDI_VERSION}/cdi-cr.yaml"
kubectl wait cdi cdi --for condition=Available --timeout=10m

# --- virtctl ------------------------------------------------------------------
if ! command -v virtctl >/dev/null; then
  OS=$(uname -s | tr A-Z a-z); ARCH=$(uname -m); [ "$ARCH" = x86_64 ] && ARCH=amd64; [ "$ARCH" = aarch64 ] && ARCH=arm64
  curl -fsSL -o /tmp/virtctl "https://github.com/kubevirt/kubevirt/releases/download/${KV_VERSION}/virtctl-${KV_VERSION}-${OS}-${ARCH}"
  chmod +x /tmp/virtctl
  echo "virtctl downloaded to /tmp/virtctl. Move it onto your PATH: sudo mv /tmp/virtctl /usr/local/bin/"
fi
echo "Done. Run scripts/verify-kvm.sh to confirm /dev/kvm exists on the KVM node."
