#!/usr/bin/env bash
# Installs Postgres + Coder (Helm) on the system nodes, then sets CODER_ACCESS_URL.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .secrets

kubectl apply -f k8s/kubevirt/namespaces.yaml

if ! kubectl -n coder get secret coder-db-password >/dev/null 2>&1; then
  PW=$(openssl rand -hex 16)
  kubectl -n coder create secret generic coder-db-password --from-literal=password="$PW"
  kubectl -n coder create secret generic coder-db-url \
    --from-literal=url="postgres://coder:${PW}@coder-db.coder.svc.cluster.local:5432/coder?sslmode=disable"
fi

kubectl apply -f k8s/coder/postgres.yaml
kubectl -n coder rollout status statefulset/coder-db --timeout=5m

helm repo add coder-v2 https://helm.coder.com/v2 >/dev/null
helm repo update >/dev/null

CODER_CHART_VERSION="${CODER_CHART_VERSION:-}"   # empty = latest; pin for repeatability
VER_ARGS=(); [ -n "$CODER_CHART_VERSION" ] && VER_ARGS=(--version "$CODER_CHART_VERSION")

# Pass 1: placeholder access URL so the service/LB gets created.
helm upgrade --install coder coder-v2/coder -n coder "${VER_ARGS[@]}" \
  -f k8s/coder/values.yaml \
  --set "coder.env[1].name=CODER_ACCESS_URL" \
  --set "coder.env[1].value=http://coder.coder.svc.cluster.local"

echo "Waiting for load balancer hostname..."
HOST=""
for i in $(seq 1 60); do
  HOST=$(kubectl -n coder get svc coder -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)
  [ -n "$HOST" ] && break; sleep 10
done
[ -n "$HOST" ] || { echo "No LB hostname after 10 min"; exit 1; }
URL="http://${HOST}"
echo "$URL" > .secrets/coder-url

# Pass 2: real access URL (agents inside the Windows VMs connect to this).
helm upgrade coder coder-v2/coder -n coder "${VER_ARGS[@]}" \
  -f k8s/coder/values.yaml \
  --set "coder.env[1].name=CODER_ACCESS_URL" \
  --set "coder.env[1].value=${URL}"
kubectl -n coder rollout status deploy/coder --timeout=5m

kubectl apply -f k8s/coder/workspace-rbac.yaml
echo
echo "Coder is at: $URL   (DNS for a new NLB can take a few minutes)"
echo "Create the first admin:  coder login $URL"
echo "NOTE: this is plain HTTP for the lab. Put a domain + ACM cert in front before real use."
